import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../../models/modem_models.dart';
import '../modem_detector.dart';
import 'modem_adapter.dart';

/// Full-featured adapter for ZTE / StarSpeed / ZXIC / Sanechips / Olax / Speed 4G CGI modems
/// (StarSpeed MF600 / 850 Pro, ZTE MF927 / MF937 / MF293N / U10s Pro, Olax MT80 / MF982).
class ZteGoformAdapter extends ModemAdapter {
  @override
  final String gatewayIp;

  @override
  final String localClientIp;

  final String modelHint;
  final bool useReqProc;
  final String customGetPath;
  final String customSetPath;
  final String preferredEncoding;
  final bool usesMultiUserLogin;
  late final http.Client _client =
      ModemDetector.createLanHttpClient(localClientIp);
  String _cookie = '';
  String _username = 'admin';
  String _password = 'admin';

  bool _didJsScan = false;
  final Map<String, List<String>> _discoveredGoforms = {};
  final Set<String> _discoveredCmds = {};

  ZteGoformAdapter({
    required this.gatewayIp,
    required this.localClientIp,
    this.modelHint = 'ZTE / StarSpeed 4G',
    this.useReqProc = false,
    this.passwordOnly = true,
    this.customGetPath = '',
    this.customSetPath = '',
    this.preferredEncoding = '',
    this.usesMultiUserLogin = false,
  });

  @override
  ModemFamily get family => ModemFamily.zteGoform;

  @override
  String get protocolName =>
      useReqProc ? 'Qualcomm / Speed 4G CGI' : 'ZTE / Star Speed Goform CGI';

  String get _getPath => customGetPath.isNotEmpty
      ? customGetPath
      : (useReqProc ? '/reqproc/proc_get' : '/goform/goform_get_cmd_process');

  String get _setPath => customSetPath.isNotEmpty
      ? customSetPath
      : (useReqProc ? '/reqproc/proc_post' : '/goform/goform_set_cmd_process');

  bool _usesSha256 = false;
  bool _primaryUses5g = false;
  final bool passwordOnly;

  Map<String, String> get _headers => {
        'Referer': 'http://$gatewayIp/index.html',
        'Origin': 'http://$gatewayIp',
        'X-Requested-With': 'XMLHttpRequest',
        if (_cookie.isNotEmpty) 'Cookie': _cookie,
      };

  static Map<String, dynamic> _parseJsonMap(String raw) {
    final clean = raw.replaceAll('\x00', '').trim();
    final start = clean.indexOf('{');
    final end = clean.lastIndexOf('}');
    if (start != -1 && end > start) {
      try {
        final dec = jsonDecode(clean.substring(start, end + 1));
        if (dec is Map<String, dynamic>) return dec;
      } catch (_) {}
    }
    return {};
  }

  void _saveCookies(Map<String, String> headers) {
    final sc = headers['set-cookie'];
    if (sc == null || sc.isEmpty) return;
    final parts = sc
        .split(RegExp(r',(?=[^;]+=[^;]+)'))
        .map((c) => c.split(';').first.trim())
        .where((s) => s.contains('='))
        .toList();
    if (parts.isNotEmpty) {
      _cookie = parts.join('; ');
    }
  }

  Future<String> _getSingleCmd(String cmd) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final uri = Uri.parse(
      'http://$gatewayIp$_getPath?isTest=false&cmd=${Uri.encodeComponent(cmd)}&_=$ts',
    );
    final res = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 4));
    _saveCookies(res.headers);
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    final map = _parseJsonMap(body);
    return (map[cmd] ?? '').toString().trim();
  }

  Future<Map<String, dynamic>> _getCmd(List<String> cmds) async {
    final cmdParam = cmds.join(',');
    final ts = DateTime.now().millisecondsSinceEpoch;
    final uri = Uri.parse(
      'http://$gatewayIp$_getPath?isTest=false&multi_data=1&cmd=${Uri.encodeComponent(cmdParam)}&_=$ts',
    );
    final res = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 5));
    _saveCookies(res.headers);
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    return _parseJsonMap(body);
  }

  static String _sha256Upper(String s) =>
      sha256.convert(utf8.encode(s)).toString().toUpperCase();

  static String _sha256Lower(String s) =>
      sha256.convert(utf8.encode(s)).toString().toLowerCase();

  static String _md5Lower(String s) =>
      md5.convert(utf8.encode(s)).toString().toLowerCase();

  Future<String> _computeAd({required bool useSha256}) async {
    try {
      var rd = await _getSingleCmd('RD');
      final vers = await _getCmd(['RD', 'wa_inner_version', 'cr_version']);
      if (rd.isEmpty) rd = (vers['RD'] ?? '').toString().trim();
      if (rd.isEmpty) return '';
      final v1 = '${vers['wa_inner_version'] ?? ''}${vers['cr_version'] ?? ''}';
      if (useSha256) {
        final h1 = _sha256Upper(v1);
        return _sha256Upper('$h1$rd');
      } else {
        final h1 = _md5Lower(v1);
        return _md5Lower('$h1$rd');
      }
    } catch (_) {
      return '';
    }
  }

  Future<bool> _setCmd(Map<String, String> fields) async {
    for (final shaMode in [_usesSha256, !_usesSha256]) {
      try {
        final ad = await _computeAd(useSha256: shaMode);
        final bodyFields = Map<String, String>.from(fields);
        bodyFields['isTest'] = 'false';
        if (ad.isNotEmpty) bodyFields['AD'] = ad;

        final encodedForm = bodyFields.entries
            .map((e) =>
                '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
            .join('&');
        final uri = Uri.parse('http://$gatewayIp$_setPath');
        final res = await _client
            .post(
              uri,
              headers: {
                ..._headers,
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: encodedForm,
            )
            .timeout(const Duration(seconds: 6));
        _saveCookies(res.headers);
        final text = utf8
            .decode(res.bodyBytes, allowMalformed: true)
            .replaceAll('\x00', '')
            .toLowerCase();
        if (text.contains('success') ||
            text.contains('"0"') ||
            text.contains('"ok"') ||
            text.contains('"result":0')) {
          _usesSha256 = shaMode;
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  /// Crawls the modem's own JavaScript service/module files ONCE after login
  /// to extract every real `goformId` (with its exact parameter names) and
  /// every `cmd` status variable supported by this exact firmware (e.g. StarSpeed MF600).
  Future<void> _ensureJsCapabilitiesScan() async {
    if (_didJsScan) return;
    _didJsScan = true;
    try {
      final candidatePaths = <String>[
        '/index.html',
        '/js/service.js',
        '/js/config/config.js',
        '/js/wifi/wifi_basic.js',
        '/js/wifi/wifi_advance.js',
        '/js/adm/others.js',
        '/js/network/net_select.js',
        '/js/network/band_selection.js',
        '/js/network/speed_limit.js',
        '/js/network/rate_limit.js',
        '/js/adm/lan.js',
      ];
      final responses = await Future.wait(
        candidatePaths.map(
          (p) => _client
              .get(Uri.parse('http://$gatewayIp$p'), headers: _headers)
              .timeout(const Duration(milliseconds: 1400))
              .catchError((_) => http.Response('', 0)),
        ),
      );

      final combinedJs = StringBuffer();
      final extraScripts = <String>{};

      for (var i = 0; i < responses.length; i++) {
        final r = responses[i];
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          final txt = utf8.decode(r.bodyBytes, allowMalformed: true);
          combinedJs.writeln(txt);
          if (i == 0) {
            for (final m in RegExp(
              r'''<script[^>]+src\s*=\s*["']([^"']+\.js[^"']*)["']''',
              caseSensitive: false,
            ).allMatches(txt)) {
              var src = (m.group(1) ?? '').trim();
              if (src.isEmpty ||
                  src.contains('jquery') ||
                  src.contains('knockout') ||
                  src.contains('underscore') ||
                  src.contains('require')) {
                continue;
              }
              if (!src.startsWith('/')) src = '/$src';
              if (!candidatePaths.contains(src)) extraScripts.add(src);
            }
          }
        }
      }

      if (extraScripts.isNotEmpty) {
        final more = await Future.wait(
          extraScripts.take(6).map(
                (p) => _client
                    .get(Uri.parse('http://$gatewayIp$p'), headers: _headers)
                    .timeout(const Duration(milliseconds: 1200))
                    .catchError((_) => http.Response('', 0)),
              ),
        );
        for (final r in more) {
          if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
            combinedJs.writeln(utf8.decode(r.bodyBytes, allowMalformed: true));
          }
        }
      }

      final js = combinedJs.toString();
      if (js.isEmpty) return;

      // 1. Extract all `{ ... goformId: "XYZ", key1: ..., key2: ... }` blocks
      final objRegex = RegExp(
        r'\{([^{}]{0,650}?goformId\s*:\s*["\x27]([A-Za-z0-9_]+)["\x27][^{}]{0,650}?)\}',
        dotAll: true,
      );
      for (final m in objRegex.allMatches(js)) {
        final block = m.group(1) ?? '';
        final gfId = (m.group(2) ?? '').trim();
        if (gfId.isEmpty) continue;
        final keys = <String>[];
        for (final km
            in RegExp(r'["\x27]?([A-Za-z0-9_]+)["\x27]?\s*:').allMatches(block)) {
          final k = km.group(1) ?? '';
          if (k.isNotEmpty &&
              k != 'goformId' &&
              k != 'isTest' &&
              k != 'AD' &&
              !keys.contains(k)) {
            keys.add(k);
          }
        }
        _discoveredGoforms[gfId] = keys;
      }
      // Also catch standalone goformId assignments
      for (final m in RegExp(r'goformId\s*[=:]\s*["\x27]([A-Za-z0-9_]+)["\x27]')
          .allMatches(js)) {
        final gfId = (m.group(1) ?? '').trim();
        if (gfId.isNotEmpty) {
          _discoveredGoforms.putIfAbsent(gfId, () => const []);
        }
      }

      // 2. Extract all `cmd: "a,b,c"` or `cmd=a,b,c` parameters
      for (final m
          in RegExp(r'cmd\s*[=:]\s*["\x27]([A-Za-z0-9_,]+)["\x27]').allMatches(js)) {
        final rawCmds = m.group(1) ?? '';
        for (final c in rawCmds.split(',')) {
          final clean = c.trim();
          if (clean.length >= 2 && clean.length <= 48) {
            _discoveredCmds.add(clean);
          }
        }
      }
    } catch (_) {}
  }

  @override
  Future<LoginOutcome> loginWithOutcome(String username, String password) async {
    _username = username.trim().isEmpty ? 'admin' : username.trim();
    _password = password;
    _didJsScan = false;

    Map<String, dynamic> pre = {};
    String ld = '';
    bool reachedServer = false;
    try {
      ld = await _getSingleCmd('LD');
      reachedServer = true;
    } catch (_) {}
    try {
      pre = await _getCmd(
          ['LD', 'loginfo', 'psw_fail_num_str', 'login_lock_time', 'modem_main_state']);
      reachedServer = true;
      if (ld.isEmpty) ld = (pre['LD'] ?? '').toString().trim();
    } catch (_) {}

    if ((pre['loginfo'] ?? '').toString().toLowerCase() == 'ok') {
      return const LoginOutcome(success: true);
    }
    final lockTime = int.tryParse((pre['login_lock_time'] ?? '').toString()) ?? 0;
    final failLeft = (pre['psw_fail_num_str'] ?? '').toString();
    if (failLeft == '0' && lockTime > 0) {
      return LoginOutcome(
        success: false,
        wrongCredentials: false,
        message:
            'المودم مقفل مؤقتاً بسبب محاولات خاطئة. انتظر ${lockTime > 60 ? '${(lockTime / 60).ceil()} دقيقة' : '$lockTime ثانية'} ثم حاول.',
      );
    }

    final candidates = <(String passEncoded, bool shaMode, bool withUser)>[];
    final b64 = base64Encode(utf8.encode(_password));
    final md5Pwd = _md5Lower(_password);
    final shaUpPwd = _sha256Upper(_password);
    final safeToFallback = failLeft != '1' && failLeft != '2';
    final primaryWithUser = !passwordOnly || usesMultiUserLogin;

    if (ld.isNotEmpty) {
      _usesSha256 = ld.length >= 48;
      if (preferredEncoding == 'base64') {
        candidates.add((b64, false, primaryWithUser));
      }
      if (preferredEncoding == 'sha256_lower') {
        candidates.add(
            (_sha256Lower('${_sha256Lower(_password)}$ld'), true, primaryWithUser));
      }
      if (ld.length == 32) {
        final innerMd5 = _md5Lower(_password);
        candidates.add((_md5Lower('$innerMd5$ld'), false, primaryWithUser));
        if (safeToFallback) {
          candidates.add((_md5Lower('$_password$ld'), false, primaryWithUser));
          candidates.add((_md5Lower('$innerMd5$ld'), false, !primaryWithUser));
          candidates.add((b64, false, primaryWithUser));
        }
      } else {
        final inner = _sha256Upper(_password);
        candidates.add((_sha256Upper('$inner$ld'), true, primaryWithUser));
        if (safeToFallback) {
          candidates.add((_sha256Upper('$_password$ld'), true, primaryWithUser));
          candidates.add((_sha256Upper('$inner$ld'), true, !primaryWithUser));
          candidates.add(
              (_sha256Lower('${_sha256Lower(_password)}$ld'), true, primaryWithUser));
          candidates.add((b64, false, primaryWithUser));
          candidates.add((_password, false, primaryWithUser));
        }
      }
    } else {
      if (preferredEncoding == 'sha256_upper' ||
          preferredEncoding == 'sha256_lower') {
        candidates.add((shaUpPwd, true, primaryWithUser));
        candidates.add((b64, false, primaryWithUser));
      } else {
        candidates.add((b64, false, primaryWithUser));
        candidates.add((_password, false, primaryWithUser));
        candidates.add((shaUpPwd, true, primaryWithUser));
      }
      if (safeToFallback) {
        candidates.add((b64, false, !primaryWithUser));
        candidates.add((_password, false, !primaryWithUser));
        candidates.add((md5Pwd, false, primaryWithUser));
      }
    }

    String lastResult = '';
    for (final (encoded, shaMode, withUser) in candidates) {
      try {
        final ad = await _computeAd(useSha256: shaMode);
        final loginGoformId =
            (usesMultiUserLogin && withUser) ? 'LOGIN_MULTI_USER' : 'LOGIN';
        final payload = <String, String>{
          'isTest': 'false',
          'goformId': loginGoformId,
          if (withUser) 'username': _username,
          'password': encoded,
          if (ad.isNotEmpty) 'AD': ad,
        };
        final encodedForm = payload.entries
            .map((e) =>
                '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
            .join('&');
        final uri = Uri.parse('http://$gatewayIp$_setPath');
        final res = await _client
            .post(
              uri,
              headers: {
                ..._headers,
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: encodedForm,
            )
            .timeout(const Duration(seconds: 5));
        reachedServer = true;
        _saveCookies(res.headers);
        final text =
            utf8.decode(res.bodyBytes, allowMalformed: true).replaceAll('\x00', '');
        final m = RegExp(r'"result"\s*:\s*"?(\w+)"?').firstMatch(text);
        lastResult = m?.group(1) ?? '';
        if (lastResult == '0' ||
            lastResult == '4' ||
            lastResult.toLowerCase() == 'ok' ||
            text.toLowerCase().contains('success')) {
          _usesSha256 = shaMode;
          return const LoginOutcome(success: true);
        }
        if (ld.isNotEmpty && !safeToFallback) break;
      } catch (_) {}
    }

    if (!reachedServer) {
      return LoginOutcome(
        success: false,
        wrongCredentials: false,
        message: 'تعذر الوصول إلى المودم ($gatewayIp) عبر الواي فاي.',
      );
    }

    String left = '';
    try {
      final post = await _getCmd(['psw_fail_num_str', 'loginfo']);
      if ((post['loginfo'] ?? '').toString().toLowerCase() == 'ok') {
        return const LoginOutcome(success: true);
      }
      left = (post['psw_fail_num_str'] ?? '').toString();
    } catch (_) {}

    if (lastResult == '1' && left.isEmpty) {
      return const LoginOutcome(
        success: false,
        wrongCredentials: false,
        message: 'رفض المودم الدخول. قد يكون مستخدماً من جهاز آخر — حاول بعد قليل.',
      );
    }
    return LoginOutcome(
      success: false,
      wrongCredentials: true,
      message: left.isNotEmpty && left != '0'
          ? 'كلمة المرور غير صحيحة (المحاولات المتبقية: $left).'
          : 'كلمة المرور غير صحيحة.',
    );
  }

  @override
  Future<void> logout() async {
    _didJsScan = false;
    await _setCmd({'goformId': 'LOGOUT'});
  }

  static int _toInt(dynamic val, [int fallback = 0]) {
    if (val == null) return fallback;
    final clean = val.toString().replaceAll(RegExp(r'[^0-9\-]'), '');
    if (clean.isEmpty || clean == '-') return fallback;
    return int.tryParse(clean) ?? fallback;
  }

  static String _pickStr(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = map[k];
      if (v != null) {
        final s = v.toString().trim();
        if (s.isNotEmpty && s != 'null' && s != 'undefined') return s;
      }
    }
    return '';
  }

  static String _decodeMaybeBase64(String raw) {
    if (raw.isEmpty) return '';
    try {
      final bytes = base64Decode(raw);
      final text = utf8.decode(bytes);
      if (text.isNotEmpty &&
          text.runes.every((r) => r >= 32 && r <= 126)) {
        return text;
      }
    } catch (_) {}
    return raw;
  }

  static String _decodeUcs2OrPlain(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length >= 4 &&
        trimmed.length % 4 == 0 &&
        RegExp(r'^[0-9a-fA-F]+$').hasMatch(trimmed)) {
      try {
        final units = <int>[];
        for (var i = 0; i < trimmed.length; i += 4) {
          final u = int.parse(trimmed.substring(i, i + 4), radix: 16);
          if (u != 0) units.add(u);
        }
        if (units.isNotEmpty) return String.fromCharCodes(units);
      } catch (_) {}
    }
    return trimmed;
  }

  static String _encodeUcs2Hex(String text) {
    final buf = StringBuffer();
    for (final unit in text.codeUnits) {
      buf.write(unit.toRadixString(16).padLeft(4, '0').toUpperCase());
    }
    return buf.toString();
  }

  static String _formatCleanDbm(String raw, String unit) {
    if (raw.isEmpty) return '-';
    final clean = raw
        .replaceAll(RegExp(r'dBm|dB', caseSensitive: false), '')
        .trim();
    if (clean.isEmpty || clean == '-' || clean == '0') return '-';
    return '$clean $unit';
  }

  Future<Map<String, dynamic>> _safeGetGroup(
    List<String> groupKeys,
    List<String> fallbackKeys,
  ) async {
    try {
      final res = await _getCmd(groupKeys);
      if (res.isNotEmpty) return res;
    } catch (_) {}
    final out = <String, dynamic>{};
    await Future.wait(
      fallbackKeys.map((k) async {
        try {
          final v = await _getSingleCmd(k);
          if (v.isNotEmpty) out[k] = v;
        } catch (_) {}
      }),
    );
    return out;
  }

  @override
  Future<ModemStatus> fetchStatus({bool forceFullRefresh = false}) async {
    await _ensureJsCapabilitiesScan();

    // Collect any extra firmware-specific speed/band/battery/apn keys discovered from JS
    final dynamicExtraCmds = _discoveredCmds
        .where((c) {
          final l = c.toLowerCase();
          return l.contains('speed') ||
              l.contains('limit') ||
              l.contains('rate') ||
              l.contains('band') ||
              l.contains('bat') ||
              l.contains('apn');
        })
        .take(14)
        .toList();

    final groups = await Future.wait([
      _safeGetGroup(
        const [
          'signalbar',
          'network_type',
          'sub_network_type',
          'network_provider',
          'lte_rsrp',
          'lte_rsrq',
          'lte_snr',
          'lte_rssi',
          'rssi',
          'rscp',
          'network_signal',
          'lte_pci',
          'cell_id',
          'lte_band',
          'wan_active_band',
          'lte_ca_pcell_band',
          'band_ind',
          'lte_band_lock',
          'network_mode',
          'net_select',
          'ppp_status',
          'wan_ipaddr',
          'roam_setting_option',
        ],
        const [
          'signalbar',
          'network_type',
          'network_provider',
          'lte_rsrp',
          'rssi',
          'lte_band',
          'wan_active_band',
          'lte_band_lock',
          'ppp_status',
          'wan_ipaddr',
        ],
      ),
      _safeGetGroup(
        const [
          'model_name',
          'hardware_version',
          'wa_inner_version',
          'lan_ipaddr',
          'dhcpStart',
          'dhcpEnd',
          'mac_address',
          'imei',
          'sim_iccid',
          'iccid',
          'sim_imsi',
          'imsi',
          'msisdn',
          'LocalNumber',
          'sim_msisdn',
        ],
        const [
          'model_name',
          'wa_inner_version',
          'lan_ipaddr',
          'imei',
          'sim_iccid',
          'sim_imsi',
          'msisdn',
        ],
      ),
      _safeGetGroup(
        const [
          'SSID1',
          'WPAPSK1',
          'WPAPSK1_encode',
          'HideSSID',
          'AuthMode',
          'MAX_Access_num',
          'MaxStaNum',
          'm_SSID',
          'm_WPAPSK1',
          'm_WPAPSK1_encode',
          'm_HideSSID',
          'm_MAX_Access_num',
          'm_ssid_enable',
          'WlanAPMode',
          'sta_count',
          'ACL_mode',
          'ACL_mac_list',
        ],
        const [
          'SSID1',
          'WPAPSK1',
          'HideSSID',
          'MAX_Access_num',
          'm_SSID',
          'm_WPAPSK1',
          'm_HideSSID',
          'm_MAX_Access_num',
          'sta_count',
          'ACL_mac_list',
        ],
      ),
      _safeGetGroup(
        const [
          'battery_vol_percent',
          'battery_value',
          'baterry_value',
          'battery_pers',
          'bat_cap',
          'battery_charging',
          'charge_state',
          'realtime_tx_bytes',
          'realtime_rx_bytes',
          'realtime_tx_thrpt',
          'realtime_rx_thrpt',
          'realtime_time',
          'monthly_rx_bytes',
          'monthly_tx_bytes',
        ],
        const [
          'battery_vol_percent',
          'battery_value',
          'battery_pers',
          'battery_charging',
          'realtime_rx_bytes',
          'realtime_tx_bytes',
          'realtime_time',
          'monthly_rx_bytes',
          'monthly_tx_bytes',
        ],
      ),
      _safeGetGroup(
        [
          'wan_apn',
          'm_profile_name',
          'ppp_username',
          'ppp_passwd',
          'speed_limit',
          'wan_speed_limit',
          'rate_limit',
          'speed_limit_switch',
          'rate_limit_switch',
          'dl_speed_limit',
          'ul_speed_limit',
          ...dynamicExtraCmds,
        ],
        [
          'wan_apn',
          'speed_limit',
          'wan_speed_limit',
          'rate_limit',
          'speed_limit_switch',
          ...dynamicExtraCmds.take(5),
        ],
      ),
    ]);

    final data = <String, dynamic>{};
    for (final g in groups) {
      data.addAll(g);
    }

    if (data.isEmpty) {
      try {
        final probe = await _getSingleCmd('modem_main_state');
        if (probe.isEmpty) {
          throw SocketException('تعذر جلب حالة المودم من $gatewayIp');
        }
      } catch (_) {
        throw SocketException('تعذر جلب حالة المودم من $gatewayIp');
      }
    }

    Map<String, dynamic> devData = {};
    try {
      devData = await _getCmd(['station_list', 'offline_station_list']);
      if (devData.isEmpty) {
        devData = await _getCmd(['station_list']);
      }
    } catch (_) {}

    // --- 1. Battery (handles both 0..100% AND ZTE/StarSpeed 0..4 `battery_pers` bars!) ---
    final pctStr = _pickStr(
      data,
      ['battery_vol_percent', 'battery_value', 'baterry_value', 'bat_cap'],
    );
    final persStr = _pickStr(data, ['battery_pers']);
    final chgStr =
        _pickStr(data, ['battery_charging', 'charge_state', 'charger_connect']);
    bool hasBat = false;
    int batPct = 0;
    if (pctStr.isNotEmpty) {
      final v = _toInt(pctStr, -1);
      if (v >= 0 && v <= 100) {
        hasBat = true;
        batPct = v;
      }
    }
    if (!hasBat && persStr.isNotEmpty) {
      final p = _toInt(persStr, -1);
      if (p >= 0) {
        hasBat = true;
        // ZTE/ZXIC `battery_pers` is 0..4 bars when `battery_vol_percent` is empty
        batPct = p <= 4 ? (p == 0 ? 10 : p * 25) : p.clamp(0, 100);
      }
    }
    final charging = chgStr == '1' || chgStr.toLowerCase() == 'charging';

    // --- 2. Session & Monthly Data Traffic ---
    final rx = _toInt(data['realtime_rx_bytes']);
    final tx = _toInt(data['realtime_tx_bytes']);
    final mRx = _toInt(data['monthly_rx_bytes']);
    final mTx = _toInt(data['monthly_tx_bytes']);
    final rxRate = _toInt(data['realtime_rx_thrpt']);
    final txRate = _toInt(data['realtime_tx_thrpt']);
    final uptime = _toInt(data['realtime_time']);

    // --- 3. Signal, dBm, Frequency Band & Band Lock State ---
    final rawBars = _toInt(_pickStr(data, ['signalbar']), -1);
    final rsrpStr =
        _pickStr(data, ['lte_rsrp', 'rsrp', 'rssi', 'lte_rssi', 'network_signal']);
    final rsrqStr = _pickStr(data, ['lte_rsrq', 'rsrq']);
    final sinrStr = _pickStr(data, ['lte_snr', 'sinr', 'snr']);
    final rssiStr = _pickStr(data, ['lte_rssi', 'rssi', 'rscp']);
    final rsrpVal = _toInt(rsrpStr, 0);
    final hasSignal = rawBars >= 0 || (rsrpVal < -40 && rsrpVal >= -145);
    int bars = rawBars >= 0 ? rawBars.clamp(0, 5) : 0;
    int sigPct = bars * 20;
    if (rsrpVal < -40 && rsrpVal >= -145) {
      sigPct = (((rsrpVal + 125) / 50.0) * 100).round().clamp(5, 100);
      if (bars == 0) bars = ((sigPct / 20.0).ceil()).clamp(1, 5);
    }

    String rawBand = _pickStr(
      data,
      ['lte_band', 'wan_active_band', 'lte_ca_pcell_band', 'band_ind', 'network_band'],
    );
    if (rawBand.isNotEmpty && !rawBand.toUpperCase().startsWith('B')) {
      final numPart = rawBand.replaceAll(RegExp(r'[^0-9]'), '');
      if (numPart.isNotEmpty) rawBand = 'B$numPart';
    }

    final lockRaw = _pickStr(data, ['lte_band_lock', 'band_select']);
    final selectedBands = <String>[];
    bool isManualBand = false;
    if (lockRaw.isNotEmpty &&
        lockRaw.toLowerCase() != 'auto' &&
        lockRaw != '0' &&
        lockRaw.toLowerCase() != '0x0' &&
        lockRaw.toLowerCase() != 'all' &&
        lockRaw.toLowerCase() != '0x1a0000800d5' &&
        lockRaw.toLowerCase() != '0x7fffffffffffffff') {
      if (lockRaw.toLowerCase().startsWith('0x')) {
        final mask = int.tryParse(lockRaw.substring(2), radix: 16) ?? 0;
        for (var b = 1; b <= 44; b++) {
          if ((mask & (1 << (b - 1))) != 0) selectedBands.add('B$b');
        }
      } else {
        for (final part in lockRaw.split(RegExp(r'[+,;\s]+'))) {
          final n = part.replaceAll(RegExp(r'[^0-9]'), '');
          if (n.isNotEmpty) selectedBands.add('B$n');
        }
      }
      isManualBand = selectedBands.isNotEmpty && selectedBands.length < 7;
    }

    final netModeRaw = _pickStr(data, ['network_mode', 'net_select']).toLowerCase();
    final networkMode = netModeRaw.contains('only_lte') || netModeRaw == '4g'
        ? '4g_only'
        : (netModeRaw.contains('wcdma') || netModeRaw.contains('3g')
            ? '3g_only'
            : 'auto');

    // --- 4. Connected & Blocked Devices ---
    final aclRaw = _pickStr(data, ['ACL_mac_list']);
    final blockedMacs = aclRaw
        .split(RegExp(r'[;,\s]+'))
        .map((s) => s.trim().toUpperCase())
        .where((s) => RegExp(r'^([0-9A-F]{2}:){5}[0-9A-F]{2}$').hasMatch(s))
        .toList();

    final devices = <ConnectedDevice>[];
    final seenMacs = <String>{};
    int idx = 0;

    void parseStationList(dynamic listObj, bool isOnline) {
      if (listObj is List) {
        for (final item in listObj) {
          if (item is Map) {
            final ip = (item['ip_addr'] ?? item['ip'] ?? '').toString().trim();
            final mac =
                (item['mac_addr'] ?? item['mac'] ?? '').toString().trim().toUpperCase();
            if (mac.isEmpty || seenMacs.contains(mac)) continue;
            seenMacs.add(mac);
            final host =
                (item['hostname'] ?? item['host_name'] ?? '').toString().trim();
            final isBlk = blockedMacs.contains(mac);
            devices.add(
              ConnectedDevice(
                index: idx++,
                name: host.isEmpty ? 'جهاز $idx' : host,
                ipAddress: ip.isEmpty ? (isOnline ? '-' : 'غير متصل') : ip,
                macAddress: mac,
                isBlocked: isBlk,
                isConnected: isOnline && !isBlk,
                isCurrentDevice: ip.isNotEmpty && ip == localClientIp,
              ),
            );
          }
        }
      }
    }

    parseStationList(devData['station_list'], true);
    parseStationList(devData['offline_station_list'], false);

    for (final bm in blockedMacs) {
      if (!seenMacs.contains(bm)) {
        devices.add(
          ConnectedDevice(
            index: idx++,
            name: 'جهاز محظور',
            ipAddress: 'محظور عبر MAC',
            macAddress: bm,
            isBlocked: true,
            isConnected: false,
          ),
        );
      }
    }

    final onlineDevices =
        devices.where((d) => d.isConnected && !d.isBlocked).length;
    final connCount =
        onlineDevices > 0 ? onlineDevices : _toInt(_pickStr(data, ['sta_count']), 0);

    final netRaw =
        _pickStr(data, ['sub_network_type', 'network_type']).toUpperCase();
    final netType = netRaw.isEmpty
        ? (rawBand.isNotEmpty ? '4G' : '')
        : (netRaw.contains('3G') || netRaw.contains('WCDMA') ? '3G' : '4G');

    final imei = _pickStr(data, ['imei', 'IMEI']);
    final iccid = _pickStr(data, ['sim_iccid', 'iccid', 'ICCID']);
    final imsi = _pickStr(data, ['sim_imsi', 'imsi', 'IMSI']);
    final modemNum = ModemStatus.extractFirstValidNumber(
      [
        _pickStr(data, ['msisdn']),
        _pickStr(data, ['LocalNumber']),
        _pickStr(data, ['sim_msisdn']),
      ],
      imei: imei,
      iccid: iccid,
      imsi: imsi,
    );

    // --- 5. Dual-Band Wi-Fi (2.4GHz `SSID1` + 5GHz/5.8GHz `m_SSID`) ---
    final ssid24 = _pickStr(data, ['SSID1']);
    final ssid5 = _pickStr(data, ['m_SSID']);
    final pass24Raw = _pickStr(data, ['WPAPSK1']);
    final pass24Enc = _pickStr(data, ['WPAPSK1_encode']);
    final pass24 =
        pass24Raw.isNotEmpty ? pass24Raw : _decodeMaybeBase64(pass24Enc);
    final pass5Raw = _pickStr(data, ['m_WPAPSK1']);
    final pass5Enc = _pickStr(data, ['m_WPAPSK1_encode']);
    final pass5 = pass5Raw.isNotEmpty ? pass5Raw : _decodeMaybeBase64(pass5Enc);

    _primaryUses5g = ssid24.isEmpty && ssid5.isNotEmpty;
    final hasBothBands = ssid24.isNotEmpty && ssid5.isNotEmpty && ssid24 != ssid5;
    final primarySsid = ssid24.isNotEmpty ? ssid24 : ssid5;
    final primaryPass = ssid24.isNotEmpty
        ? (pass24.isNotEmpty ? pass24 : pass5)
        : (pass5.isNotEmpty ? pass5 : pass24);
    final primaryHidden = ssid24.isNotEmpty
        ? _pickStr(data, ['HideSSID']) == '1'
        : _pickStr(data, ['m_HideSSID', 'HideSSID']) == '1';

    final max24 = _toInt(_pickStr(data, ['MAX_Access_num', 'MaxStaNum']), 0);
    final max5 = _toInt(_pickStr(data, ['m_MAX_Access_num']), 0);
    final realMaxClients = max24 >= 2 ? max24 : (max5 >= 2 ? max5 : 0);

    // --- 6. Speed Limit Detection (StarSpeed MF600 `إعداد حدود السرعة` & ZXIC/ZTE) ---
    final speedValStr = _pickStr(
      data,
      [
        'speed_limit',
        'wan_speed_limit',
        'rate_limit',
        'dl_speed_limit',
        ...dynamicExtraCmds.where(
          (k) =>
              (k.toLowerCase().contains('speed') ||
                  k.toLowerCase().contains('rate')) &&
              !k.toLowerCase().contains('switch'),
        ),
      ],
    );
    final speedSwitchStr = _pickStr(
      data,
      [
        'speed_limit_switch',
        'rate_limit_switch',
        ...dynamicExtraCmds.where((k) => k.toLowerCase().contains('switch')),
      ],
    );
    final jsHasSpeedLimit = _discoveredGoforms.keys.any((g) {
          final u = g.toUpperCase();
          return u.contains('SPEED') || u.contains('RATE_LIMIT');
        }) ||
        _discoveredCmds.any((c) {
          final l = c.toLowerCase();
          return l.contains('speed_limit') || l.contains('rate_limit');
        });
    final hasSpeedLimitFeature =
        speedValStr.isNotEmpty || speedSwitchStr.isNotEmpty || jsHasSpeedLimit;

    int dlMbps = _toInt(speedValStr, 0);
    if (dlMbps > 1000) {
      // Convert Kbps to Mbps if firmware stores Kbps
      dlMbps = (dlMbps / 1000).round();
    }
    final speedEnabled = speedSwitchStr.isNotEmpty
        ? (speedSwitchStr == '1' || speedSwitchStr.toLowerCase() == 'on')
        : dlMbps > 0;

    // --- 7. WAN, APN & LAN/DHCP ---
    final wanIp = _pickStr(data, ['wan_ipaddr']);
    final pppLow = _pickStr(data, ['ppp_status']).toLowerCase();
    final wanConn = (pppLow.contains('connect') && !pppLow.contains('disconnect')) ||
        (wanIp.isNotEmpty && wanIp != '0.0.0.0' && wanIp != '-');
    final apnName = _pickStr(data, ['wan_apn', 'apn_name', 'm_profile_name']);
    final apnUser = _pickStr(data, ['ppp_username']);
    final apnPass = _pickStr(data, ['ppp_passwd']);

    final jsHasBandLock = _discoveredGoforms.keys.any(
          (g) => g.toUpperCase().contains('BAND'),
        ) ||
        lockRaw.isNotEmpty ||
        rawBand.isNotEmpty;

    return ModemStatus(
      hasBattery: hasBat,
      batteryPercent: batPct,
      isCharging: charging,
      rxBytes: rx,
      txBytes: tx,
      totalBytes: rx + tx,
      monthlyRxBytes: mRx,
      monthlyTxBytes: mTx,
      rxRateBps: rxRate,
      txRateBps: txRate,
      uptimeSeconds: uptime,
      networkType: netType,
      operatorName: _pickStr(data, ['network_provider']),
      signalBars: bars,
      signalPercent: sigPct,
      band: rawBand,
      rsrp: _formatCleanDbm(rsrpStr, 'dBm'),
      rsrq: _formatCleanDbm(rsrqStr, 'dB'),
      sinr: _formatCleanDbm(sinrStr, 'dB'),
      rssi: _formatCleanDbm(rssiStr, 'dBm'),
      pci: _pickStr(data, ['lte_pci']).isNotEmpty ? _pickStr(data, ['lte_pci']) : '-',
      cellId: _pickStr(data, ['cell_id']).isNotEmpty ? _pickStr(data, ['cell_id']) : '-',
      wanConnected: wanConn,
      roamingEnabled: _pickStr(data, ['roam_setting_option']) == 'on' ||
          _pickStr(data, ['roam_setting_option']) == '1',
      apnName: apnName,
      apnUsername: apnUser,
      apnPassword: apnPass,
      modemPhoneNumber: modemNum,
      deviceModel: () {
        final m = _pickStr(data, ['model_name']);
        if (m.isNotEmpty) return m;
        final hw = _pickStr(data, ['hardware_version']);
        if (hw.isNotEmpty) return hw;
        return modelHint;
      }(),
      wanIp: wanIp.isNotEmpty ? wanIp : '-',
      lanIp: _pickStr(data, ['lan_ipaddr']).isNotEmpty
          ? _pickStr(data, ['lan_ipaddr'])
          : gatewayIp,
      dhcpStartIp: _pickStr(data, ['dhcpStart']),
      dhcpEndIp: _pickStr(data, ['dhcpEnd']),
      macAddress: _pickStr(data, ['mac_address']).isNotEmpty
          ? _pickStr(data, ['mac_address'])
          : '-',
      currentDeviceMac: devices
              .where((d) => d.isCurrentDevice)
              .map((d) => d.macAddress)
              .firstOrNull ??
          '',
      imei: imei.isEmpty ? '-' : imei,
      iccid: iccid.isEmpty ? '-' : iccid,
      imsi: imsi.isEmpty ? '-' : imsi,
      softwareVersion: _pickStr(data, ['wa_inner_version']).isNotEmpty
          ? _pickStr(data, ['wa_inner_version'])
          : '-',
      hardwareVersion: _pickStr(data, ['hardware_version']).isNotEmpty
          ? _pickStr(data, ['hardware_version'])
          : '-',
      ssid: primarySsid,
      wifiPassword: primaryPass,
      isHiddenSsid: primaryHidden,
      securityMode: _pickStr(data, ['AuthMode']).isNotEmpty
          ? _pickStr(data, ['AuthMode'])
          : 'WPA2PSK',
      maxClients: realMaxClients > 0 ? realMaxClients : 10,
      ssid5g: hasBothBands ? ssid5 : '',
      wifiPassword5g: hasBothBands ? (pass5.isNotEmpty ? pass5 : primaryPass) : '',
      isHiddenSsid5g: _pickStr(data, ['m_HideSSID']) == '1',
      maxClients5g: max5 >= 2 ? max5 : (realMaxClients > 0 ? realMaxClients : 10),
      wifi5gEnabled: hasBothBands && _pickStr(data, ['m_ssid_enable']) != '0',
      connectedDevicesCount: connCount,
      isManualBand: isManualBand,
      networkMode: networkMode,
      selectedBands: selectedBands,
      speedLimitEnabled: speedEnabled,
      downloadLimitMbps: dlMbps > 0 ? dlMbps : 10,
      uploadLimitMbps: dlMbps > 0 ? (dlMbps ~/ 2).clamp(1, 500) : 5,
      adminUsername: _username,
      adminPassword: _password,
      devices: devices,
      blockedMacs: blockedMacs,
      capabilities: ModemCapabilities(
        hasBattery: hasBat,
        hasDataUsage: _pickStr(data, ['realtime_rx_bytes', 'monthly_rx_bytes']).isNotEmpty ||
            rx > 0 ||
            tx > 0 ||
            mRx > 0,
        hasUptime: uptime > 0,
        hasSignalMetrics: hasSignal,
        hasConnectedDevices:
            devices.isNotEmpty || _pickStr(data, ['sta_count']).isNotEmpty,
        hasCellularSwitch: true,
        hasBandLock: jsHasBandLock,
        hasApnSettings: true,
        hasSpeedLimit: hasSpeedLimitFeature,
        hasTrafficClear: true,
        hasWifiEdit: primarySsid.isNotEmpty,
        hasDualBandWifi: hasBothBands,
        hasMaxClients: realMaxClients >= 2,
        hasHideSsid: primarySsid.isNotEmpty,
        hasLcdQrToggle: false,
        hasDeviceBlock: _pickStr(data, ['ACL_mode', 'ACL_mac_list']).isNotEmpty ||
            devData.isNotEmpty ||
            _discoveredGoforms.containsKey('ACL_MAC_SET'),
        hasDeviceRename: devData.isNotEmpty,
        hasReboot: true,
        hasPowerOff: hasBat,
        hasAdminPassword: true,
        hasSms: true,
        hasSmsSend: true,
      ),
    );
  }

  @override
  Future<bool> toggleMobileData(bool enable) async {
    return _setCmd({
      'goformId': enable ? 'CONNECT_NETWORK' : 'DISCONNECT_NETWORK',
    });
  }

  @override
  Future<bool> setApnConfig({
    required String apn,
    String username = '',
    String password = '',
  }) async {
    final authMode = username.isEmpty ? 'none' : 'pap_and_chap';
    if (await _setCmd({
      'goformId': 'APN_PROC_EX',
      'apn_mode': 'manual',
      'apn_action': 'save',
      'profile_name': apn,
      'wan_apn': apn,
      'pdp_type': 'IPv4v6',
      'ppp_auth_mode': authMode,
      'ppp_username': username,
      'ppp_passwd': password,
      'index': '1',
    })) {
      await _setCmd({
        'goformId': 'APN_PROC_EX',
        'apn_mode': 'manual',
        'apn_action': 'set_default',
        'index': '1',
      });
      return true;
    }
    return _setCmd({
      'goformId': 'SET_APN',
      'wan_apn': apn,
      'ppp_username': username,
      'ppp_passwd': password,
    });
  }

  @override
  Future<bool> clearTrafficStats() async {
    if (await _setCmd({'goformId': 'RESET_DATA_COUNTER'})) return true;
    return _setCmd({'goformId': 'CLEAR_TRAFFIC_STATISTICS'});
  }

  @override
  Future<bool> updateWifi({
    required String ssid,
    required String password,
    required bool hideSsid,
    required int maxClients,
  }) async {
    if (_primaryUses5g) {
      return updateWifi5g(
        ssid: ssid,
        password: password,
        hideSsid: hideSsid,
        maxClients: maxClients,
        enabled: true,
      );
    }
    final hideVal = hideSsid ? '1' : '0';
    return _setCmd({
      'goformId': 'SET_WIFI_INFO',
      'SSID1': ssid,
      'WPAPSK1': password,
      'WPAPSK1_encode': base64Encode(utf8.encode(password)),
      'HideSSID': hideVal,
      'broadcastSSID': hideVal,
      'NoForwarding': '0',
      'MAX_Access_num': '$maxClients',
      'AuthMode': 'WPA2PSK',
      'EncrypType': 'AES',
    });
  }

  @override
  Future<bool> updateWifi5g({
    required String ssid,
    required String password,
    required bool hideSsid,
    required int maxClients,
    bool enabled = true,
  }) async {
    final hideVal = hideSsid ? '1' : '0';
    if (await _setCmd({
      'goformId': 'SET_WIFI_INFO',
      'm_SSID': ssid,
      'm_WPAPSK1': password,
      'm_WPAPSK1_encode': base64Encode(utf8.encode(password)),
      'm_HideSSID': hideVal,
      'm_broadcastSSID': hideVal,
      'm_NoForwarding': '0',
      'm_MAX_Access_num': '$maxClients',
      'm_ssid_enable': enabled ? '1' : '0',
      'm_AuthMode': 'WPA2PSK',
      'm_EncrypType': 'AES',
    })) {
      return true;
    }
    return _setCmd({
      'goformId': 'SET_WIFI_5G_INFO',
      'm_SSID': ssid,
      'm_WPAPSK1': password,
      'm_WPAPSK1_encode': base64Encode(utf8.encode(password)),
      'm_HideSSID': hideVal,
      'm_broadcastSSID': hideVal,
      'm_MAX_Access_num': '$maxClients',
      'm_ssid_enable': enabled ? '1' : '0',
    });
  }

  @override
  Future<bool> setBandConfig({
    required bool manualMode,
    required String networkMode,
    required List<String> bands,
  }) async {
    await _ensureJsCapabilitiesScan();
    final netVal = networkMode == '4g_only'
        ? 'Only_LTE'
        : (networkMode == '3g_only' ? 'Only_WCDMA' : 'NETWORK_auto');

    // Apply network mode (4G Only / Auto / 3G)
    await _setCmd({
      'goformId': 'SET_NETWORK_MODE',
      'network_mode': netVal,
    });
    await _setCmd({
      'goformId': 'SET_BEARER_PREFERENCE',
      'BearerPreference': netVal,
    });

    if (!manualMode || bands.isEmpty) {
      if (await _setCmd({
        'goformId': 'BAND_SELECT',
        'is_gw_band': '0',
        'gw_band_mask': '0',
        'is_lte_band': '1',
        'lte_band_mask': '0x1a0000800d5',
      })) {
        return true;
      }
      if (await _setCmd({
        'goformId': 'SET_NETWORK_BAND_LOCK',
        'lte_band_lock': 'AUTO',
      })) {
        return true;
      }
      return _setCmd({
        'goformId': 'SET_LTE_BAND_LOCK',
        'lte_band_lock': '0x1a0000800d5',
        'band_select': 'auto',
      });
    }

    int mask = 0;
    final nums = <String>[];
    for (final b in bands) {
      final num = int.tryParse(b.toUpperCase().replaceAll('B', '').trim());
      if (num != null && num >= 1 && num <= 44) {
        mask |= (1 << (num - 1));
        nums.add('$num');
      }
    }
    final hexMask = '0x${mask.toRadixString(16)}';
    final firstNum = nums.isNotEmpty ? nums.first : '3';

    // 1. Try any firmware-specific band-lock goformId discovered directly from modem JS
    for (final entry in _discoveredGoforms.entries) {
      final gf = entry.key;
      if (!gf.toUpperCase().contains('BAND')) continue;
      final payload = <String, String>{'goformId': gf};
      for (final k in entry.value) {
        final kl = k.toLowerCase();
        if (kl.contains('mask')) {
          payload[k] = hexMask;
        } else if (kl == 'is_lte_band') {
          payload[k] = '1';
        } else if (kl == 'is_gw_band' || kl == 'gw_band_mask') {
          payload[k] = '0';
        } else if (kl.contains('band')) {
          payload[k] = nums.length == 1 ? firstNum : hexMask;
        }
      }
      if (payload.length > 1 && await _setCmd(payload)) return true;
    }

    // 2. Standard Qualcomm ZTE & Sanechips/ZXIC (StarSpeed MF600) fallbacks
    if (await _setCmd({
      'goformId': 'BAND_SELECT',
      'is_gw_band': '0',
      'gw_band_mask': '0',
      'is_lte_band': '1',
      'lte_band_mask': hexMask,
    })) {
      return true;
    }
    if (await _setCmd({
      'goformId': 'SET_NETWORK_BAND_LOCK',
      'lte_band_lock': hexMask,
      'band': firstNum,
    })) {
      return true;
    }
    return _setCmd({
      'goformId': 'SET_LTE_BAND_LOCK',
      'lte_band_lock': firstNum,
      'lte_band_mask': hexMask,
    });
  }

  @override
  Future<bool> setSpeedLimit({
    required bool enabled,
    required int downloadMbps,
    required int uploadMbps,
  }) async {
    await _ensureJsCapabilitiesScan();
    final mbpsVal = enabled ? '$downloadMbps' : '0';
    final ulVal = enabled ? '$uploadMbps' : '0';
    final swVal = enabled ? '1' : '0';

    // 1. Use exact goformId & parameter names discovered from this modem's JS!
    for (final entry in _discoveredGoforms.entries) {
      final gf = entry.key;
      final u = gf.toUpperCase();
      if (!u.contains('SPEED') && !u.contains('RATE_LIMIT')) continue;
      final payload = <String, String>{'goformId': gf};
      for (final k in entry.value) {
        final kl = k.toLowerCase();
        if (kl.contains('switch') || kl.contains('enable') || kl.contains('mode')) {
          payload[k] = swVal;
        } else if (kl.contains('ul') || kl.contains('up')) {
          payload[k] = ulVal;
        } else {
          payload[k] = mbpsVal;
        }
      }
      if (payload.length == 1) {
        payload['speed_limit'] = mbpsVal;
        payload['speed_limit_switch'] = swVal;
      }
      if (await _setCmd(payload)) return true;
    }

    // 2. Standard StarSpeed MF600 / ZXIC / ZTE speed-limit goformIds
    for (final candidate in <Map<String, String>>[
      {
        'goformId': 'SET_SPEED_LIMIT',
        'speed_limit_switch': swVal,
        'speed_limit': mbpsVal,
        'wan_speed_limit': mbpsVal,
        'dl_speed_limit': mbpsVal,
        'ul_speed_limit': ulVal,
      },
      {
        'goformId': 'SPEED_LIMIT_SETTING',
        'speed_limit_switch': swVal,
        'speed_limit': mbpsVal,
        'rate_limit': mbpsVal,
      },
      {
        'goformId': 'RATE_LIMIT_SETTING',
        'rate_limit_switch': swVal,
        'rate_limit': mbpsVal,
        'speed_limit': mbpsVal,
      },
      {
        'goformId': 'SET_LIMIT_SPEED',
        'limit_speed_enable': swVal,
        'limit_speed': mbpsVal,
        'speed_limit': mbpsVal,
      },
    ]) {
      if (await _setCmd(candidate)) return true;
    }
    return false;
  }

  @override
  Future<bool> blockMacAddress(String macAddress) async {
    final norm = macAddress.trim().toUpperCase();
    final sent = await _setCmd({
      'goformId': 'ACL_MAC_SET',
      'ACL_mode': '2',
      'mac_addr': norm,
      'action': 'add',
    });
    if (!sent) return false;
    await Future.delayed(const Duration(seconds: 2));
    try {
      final check = await _getCmd(['ACL_mac_list']);
      return (check['ACL_mac_list'] ?? '')
          .toString()
          .toUpperCase()
          .contains(norm);
    } catch (_) {
      return sent;
    }
  }

  @override
  Future<bool> unblockMacAddress(String macAddress) async {
    final norm = macAddress.trim().toUpperCase();
    final sent = await _setCmd({
      'goformId': 'ACL_MAC_SET',
      'ACL_mode': '2',
      'mac_addr': norm,
      'action': 'del',
    });
    if (!sent) return false;
    await Future.delayed(const Duration(seconds: 2));
    try {
      final check = await _getCmd(['ACL_mac_list']);
      return !(check['ACL_mac_list'] ?? '')
          .toString()
          .toUpperCase()
          .contains(norm);
    } catch (_) {
      return sent;
    }
  }

  @override
  Future<bool> setDeviceBlock({
    required ConnectedDevice device,
    required bool block,
  }) {
    if (device.isCurrentDevice && block) return Future.value(false);
    return block
        ? blockMacAddress(device.macAddress)
        : unblockMacAddress(device.macAddress);
  }

  @override
  Future<bool> renameDevice({
    required ConnectedDevice device,
    required String newName,
  }) async {
    return _setCmd({
      'goformId': 'EDIT_DEVICE_NAME',
      'mac': device.macAddress,
      'hostname': newName,
    });
  }

  @override
  Future<bool> setLcdQrCode(bool visibleOnModemScreen) async => false;

  @override
  Future<bool> changeAdminPassword(String newPassword) async {
    final oldB64 = base64Encode(utf8.encode(_password));
    final newB64 = base64Encode(utf8.encode(newPassword));
    final ok = await _setCmd({
      'goformId': 'CHANGE_PASSWORD',
      'oldPassword': oldB64,
      'newPassword': newB64,
    });
    if (ok) _password = newPassword;
    return ok;
  }

  @override
  Future<bool> rebootModem() async => _setCmd({'goformId': 'REBOOT_DEVICE'});

  @override
  Future<bool> powerOffModem() async => _setCmd({'goformId': 'SHUTDOWN_DEVICE'});

  @override
  Future<List<SmsMessage>> fetchSmsInbox() async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final uri = Uri.parse(
        'http://$gatewayIp$_getPath?isTest=false&cmd=sms_data_total&page=0&data_per_page=25&mem_store=1&tags=10&order_by=order+by+id+desc&_=$ts',
      );
      final res = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 5));
      final map = _parseJsonMap(utf8.decode(res.bodyBytes, allowMalformed: true));
      final msgs = map['messages'];
      if (msgs is List) {
        return [
          for (var i = 0; i < msgs.length; i++)
            if (msgs[i] is Map)
              SmsMessage(
                id: (msgs[i]['id'] ?? '$i').toString(),
                sender: (msgs[i]['number'] ?? 'غير معروف').toString(),
                content: _decodeUcs2OrPlain((msgs[i]['content'] ?? '').toString()),
                timestamp: (msgs[i]['date'] ?? '').toString(),
                isUnread: (msgs[i]['tag'] ?? '').toString() == '1',
              ),
        ];
      }
    } catch (_) {}
    return [];
  }

  @override
  Future<bool> sendSms({
    required String phoneNumber,
    required String message,
  }) async {
    final now = DateTime.now();
    final smsTime =
        '${(now.year % 100).toString().padLeft(2, '0')};${now.month.toString().padLeft(2, '0')};${now.day.toString().padLeft(2, '0')};${now.hour.toString().padLeft(2, '0')};${now.minute.toString().padLeft(2, '0')};${now.second.toString().padLeft(2, '0')};+3';
    return _setCmd({
      'goformId': 'SEND_SMS',
      'notCallback': 'true',
      'Number': phoneNumber,
      'sms_time': smsTime,
      'MessageBody': _encodeUcs2Hex(message),
      'ID': '-1',
      'encode_type': 'UNICODE',
    });
  }

  @override
  Future<bool> deleteSms(String id) async {
    return _setCmd({
      'goformId': 'DELETE_SMS',
      'msg_id': id.endsWith(';') ? id : '$id;',
      'notCallback': 'true',
    });
  }

  @override
  Future<(bool, String)> unlockDeveloperMode() async {
    final r1 = await _setCmd({
      'goformId': 'SET_DEVICE_MODE',
      'debug_enable': '1',
    });
    final r2 = await _setCmd({
      'goformId': 'USB_MODE_SWITCH',
      'usb_mode': '6',
    });
    final r3 = await _setCmd({
      'goformId': 'ADB_SETTING',
      'adb_switch': '1',
      'adb_enable': '1',
      'adb_tcp': '1',
      'adb_port': '5555',
    });
    final r4 = await _setCmd({
      'goformId': 'OPEN_TELNET',
      'telnet_switch': '1',
      'telnet_enable': '1',
    });

    bool tcpOpen = false;
    for (final port in [5555, 23]) {
      try {
        final s = await ModemDetector.connectLanSocket(
          gatewayIp,
          port,
          localIp: localClientIp,
          timeout: const Duration(milliseconds: 700),
        );
        s.destroy();
        tcpOpen = true;
        break;
      } catch (_) {}
    }

    if (tcpOpen) {
      return (
        true,
        'تم فتح منافذ المطورين (ADB 5555 / Telnet 23) عبر الواي فاي مباشرة!'
      );
    }
    if (r1 || r2 || r3 || r4) {
      return (
        true,
        'تم تفعيل وضع المطورين (USB ADB Debug) في المودم! (يعمل عند التوصيل بكيبل USB، بينما منافذ الواي فاي 5555/23 مقفلة من النظام؛ يمكنك تخصيص شاشة المودم وصفحة الويب من الأدوات أدناه فوراً).'
      );
    }
    return (
      false,
      'هذا الإصدار مقفل برمجياً ولا يقبل تفعيل ADB عبر الواي فاي (يتطلب وضع التفليش عبر USB).'
    );
  }

  @override
  Future<(bool, String)> checkFirmwareUpdate() async {
    await _setCmd({
      'goformId': 'CHECK_NEW_VERSION',
      'if_has_select': 'check_now',
    });
    await Future.delayed(const Duration(seconds: 1));
    final st = await _getCmd(
        ['fota_new_version_state', 'new_version_state', 'wa_inner_version']);
    final cur = _pickStr(st, ['wa_inner_version']);
    final fota = _pickStr(st, ['fota_new_version_state', 'new_version_state']);
    if (fota == 'version_has_new' || fota == '1' || fota == 'has_new_version') {
      return (true, 'يتوفر تحديث رسمي جديد لنظام المودم على خادم الشركة!');
    }
    return (
      true,
      cur.isNotEmpty
          ? 'نظام المودم يعمل حالياً على آخر إصدار متاح ($cur).'
          : 'تم فحص التحديثات: لا يوجد تحديث هوائي جديد حالياً.'
    );
  }

  @override
  Future<(bool, String)> forceArabicLocale({
    String signature = 'تطوير زيد الريمي',
  }) async {
    final ok = await _setCmd({
      'goformId': 'SET_LANGUAGE',
      'Language': 'ar',
      'lang': 'ar',
      'locale': 'ar',
    });
    if (ok) {
      return (
        true,
        'تم تفعيل اللغة العربية في إعدادات المودم الأصلية (NVRAM) بنجاح! (ستبقى مفعلة حتى عمل ضبط مصنع، ويمكنك أيضاً فتح واجهة المودم المعربة • $signature).'
      );
    }
    return (
      false,
      'لا تتوفر حزمة عربية مخفية في هذا الإصدار — افتح (واجهة المودم المعربة • $signature) لتصفحه بالعربية الكاملة.'
    );
  }

  @override
  Future<(bool, String)> updateModemScreenDisplay({
    required String primaryText,
    String? secondaryText,
    String? passwordText,
    required ModemStatus currentStatus,
  }) async {
    final pText = primaryText.trim();
    final sText = (secondaryText ?? '').trim();
    final newPass = (passwordText != null && passwordText.trim().length >= 8)
        ? passwordText.trim()
        : currentStatus.wifiPassword;

    // Probe live Wi-Fi & AP mode state so we update the exact band(s) shown on the LCD screen
    final live = await _safeGetGroup(
      const ['SSID1', 'm_SSID', 'm_ssid_enable', 'WlanAPMode'],
      const ['SSID1', 'm_SSID'],
    );
    final live24 = _pickStr(live, ['SSID1']);
    final live5 = _pickStr(live, ['m_SSID']);
    final is5gOnly = (live24.isEmpty && live5.isNotEmpty) || _primaryUses5g;

    // Best-effort device/display label NVRAM update if firmware supports it
    await _setCmd({
      'goformId': 'SET_DEVICE_NAME',
      'device_name': pText,
    });

    bool okPrimary = false;
    bool okSecondary = false;

    if (is5gOnly && sText.isEmpty) {
      // StarSpeed MF600 in 5.8GHz mode (`MF600-5.8G-...`): update `m_SSID` directly!
      okPrimary = await updateWifi5g(
        ssid: pText,
        password: newPass,
        hideSsid: currentStatus.isHiddenSsid,
        maxClients: currentStatus.maxClients > 0 ? currentStatus.maxClients : 10,
        enabled: true,
      );
      if (!okPrimary) {
        okPrimary = await _setCmd({
          'goformId': 'SET_WIFI_INFO',
          'SSID1': pText,
          'm_SSID': pText,
          'WPAPSK1': newPass,
          'WPAPSK1_encode': base64Encode(utf8.encode(newPass)),
          'm_WPAPSK1': newPass,
          'm_WPAPSK1_encode': base64Encode(utf8.encode(newPass)),
          'HideSSID': currentStatus.isHiddenSsid ? '1' : '0',
          'broadcastSSID': currentStatus.isHiddenSsid ? '1' : '0',
          'm_HideSSID': currentStatus.isHiddenSsid ? '1' : '0',
          'm_broadcastSSID': currentStatus.isHiddenSsid ? '1' : '0',
        });
      }
    } else {
      okPrimary = await _setCmd({
        'goformId': 'SET_WIFI_INFO',
        'SSID1': pText,
        'WPAPSK1': newPass,
        'WPAPSK1_encode': base64Encode(utf8.encode(newPass)),
        'HideSSID': currentStatus.isHiddenSsid ? '1' : '0',
        'broadcastSSID': currentStatus.isHiddenSsid ? '1' : '0',
        'NoForwarding': '0',
        'MAX_Access_num':
            '${currentStatus.maxClients > 0 ? currentStatus.maxClients : 10}',
        'AuthMode': 'WPA2PSK',
        'EncrypType': 'AES',
      });
      if (sText.isNotEmpty) {
        final pass5 = currentStatus.wifi5gPassword.isNotEmpty
            ? currentStatus.wifi5gPassword
            : newPass;
        okSecondary = await updateWifi5g(
          ssid: sText,
          password: pass5,
          hideSsid: currentStatus.isHidden5gSsid,
          maxClients:
              currentStatus.maxClients5g > 0 ? currentStatus.maxClients5g : 10,
          enabled: true,
        );
      } else if (live5.isNotEmpty && live5 == currentStatus.ssid) {
        // Also sync 5.8GHz if it was mirroring the main screen line
        await updateWifi5g(
          ssid: pText,
          password: currentStatus.wifi5gPassword.isNotEmpty
              ? currentStatus.wifi5gPassword
              : newPass,
          hideSsid: currentStatus.isHidden5gSsid,
          maxClients:
              currentStatus.maxClients5g > 0 ? currentStatus.maxClients5g : 10,
          enabled: true,
        );
      }
    }

    if (okPrimary || okSecondary) {
      return (
        true,
        sText.isNotEmpty && okSecondary
            ? 'تم تحديث شاشة المودم بنجاح: السطر الأول ($pText) والسطر الثاني ($sText)! (ملاحظة: إذا تغير اسم الواي فاي قد تحتاج لإعادة الاتصال بالشبكة الجديدة).'
            : 'تم تحديث شاشة المودم بنجاح ليظهر عليها ($pText)! (ملاحظة: إذا تغير اسم الواي فاي أعد الاتصال بالاسم الجديد).'
      );
    }
    return (
      false,
      'رفض المودم النص المدخل — بعض شاشات المودمات تقبل الحروف الإنجليزية والأرقام فقط بدون رموز خاصة (جرّب زر Zaid Al-Raimi 4G).'
    );
  }
}
