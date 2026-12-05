import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../../models/modem_models.dart';
import '../modem_detector.dart';
import 'modem_adapter.dart';

/// Adapter for ZTE / ZLT / Olax / Sanechips CGI modems
/// (ZTE MF927, MF293N, ZLT M30/M90 Pro, Olax MT80/MT80 Pro/MF982).
class ZteGoformAdapter implements ModemAdapter {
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

  ZteGoformAdapter({
    required this.gatewayIp,
    required this.localClientIp,
    this.modelHint = 'ZTE / Olax 4G',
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

  /// Queries a single ZTE parameter WITHOUT `multi_data=1` (required by `LD` & `RD`
  /// on 2023-2025 ZTE / ZXIC / Star Speed 4G firmwares).
  Future<String> _getSingleCmd(String cmd) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final uri = Uri.parse(
      'http://$gatewayIp$_getPath?isTest=false&cmd=${Uri.encodeComponent(cmd)}&_=$ts',
    );
    final res = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 5));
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
        if (text.contains('success') || text.contains('"0"') || text.contains('"ok"')) {
          _usesSha256 = shaMode;
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  @override
  Future<LoginOutcome> loginWithOutcome(String username, String password) async {
    _username = username.trim().isEmpty ? 'admin' : username.trim();
    _password = password;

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
      // Demo-Webs / Qualcomm / Olax / Speed 4G / Star Speed (no LD):
      // Base64(pwd) is #1, followed by plain(pwd), SHA256(pwd), MD5(pwd)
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
        // Stop early if remaining attempts dropped low to prevent modem lockout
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
    await _setCmd({'goformId': 'LOGOUT'});
  }

  static int _toInt(dynamic val, [int fallback = 0]) {
    if (val == null) return fallback;
    final clean = val.toString().replaceAll(RegExp(r'[^0-9\-]'), '');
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

  /// Queries a compact group of keys; if a strict ZTE/ZXIC/StarSpeed firmware
  /// returns `{}` due to an unsupported key in `multi_data=1`, falls back to
  /// querying `fallbackKeys` individually so telemetry never fails.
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
    final groups = await Future.wait([
      _safeGetGroup(
        const [
          'signalbar',
          'network_type',
          'network_provider',
          'lte_rsrp',
          'lte_rsrq',
          'lte_snr',
          'lte_rssi',
          'lte_pci',
          'cell_id',
          'wan_active_band',
          'lte_ca_pcell_band',
          'ppp_status',
          'wan_ipaddr',
        ],
        const ['signalbar', 'network_type', 'network_provider', 'lte_rsrp', 'ppp_status', 'wan_ipaddr'],
      ),
      _safeGetGroup(
        const [
          'model_name',
          'hardware_version',
          'wa_inner_version',
          'lan_ipaddr',
          'mac_address',
          'imei',
          'sim_iccid',
          'sim_imsi',
          'msisdn',
          'LocalNumber',
          'sim_msisdn',
        ],
        const ['model_name', 'wa_inner_version', 'imei', 'sim_iccid', 'msisdn'],
      ),
      _safeGetGroup(
        const [
          'SSID1',
          'm_SSID',
          'WPAPSK1',
          'WPAPSK1_encode',
          'HideSSID',
          'AuthMode',
          'MAX_Access_num',
          'sta_count',
          'ACL_mode',
          'ACL_mac_list',
        ],
        const ['SSID1', 'm_SSID', 'WPAPSK1', 'HideSSID', 'MAX_Access_num', 'sta_count'],
      ),
      _safeGetGroup(
        const [
          'battery_value',
          'battery_pers',
          'battery_vol_percent',
          'battery_charging',
          'realtime_tx_bytes',
          'realtime_rx_bytes',
          'realtime_tx_thrpt',
          'realtime_rx_thrpt',
          'realtime_time',
        ],
        const ['battery_pers', 'battery_charging', 'realtime_rx_bytes', 'realtime_tx_bytes', 'realtime_time'],
      ),
    ]);

    final data = <String, dynamic>{};
    for (final g in groups) {
      data.addAll(g);
    }

    if (data.isEmpty) {
      // Last-resort check if modem is still reachable on LAN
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

    final batVal = _toInt(
      data['battery_vol_percent'] ?? data['battery_pers'] ?? data['battery_value'],
      -1,
    );
    final hasBat = batVal >= 0;
    final batPct = hasBat ? batVal.clamp(0, 100) : 0;
    final charging = (data['battery_charging'] ?? '').toString() == '1';

    final rx = _toInt(data['realtime_rx_bytes']);
    final tx = _toInt(data['realtime_tx_bytes']);
    final rxRate = _toInt(data['realtime_rx_thrpt']);
    final txRate = _toInt(data['realtime_tx_thrpt']);
    final uptime = _toInt(data['realtime_time']);

    final rawBars = _toInt(data['signalbar'], -1);
    final rsrpStr = _pickStr(data, ['lte_rsrp', 'rsrp', 'rscp']);
    final rsrqStr = _pickStr(data, ['lte_rsrq', 'rsrq']);
    final sinrStr = _pickStr(data, ['lte_snr', 'sinr', 'snr']);
    final rssiStr = _pickStr(data, ['lte_rssi', 'rssi']);
    final rsrpVal = _toInt(rsrpStr, 0);
    final hasSignal = rawBars >= 0 || (rsrpVal < -40 && rsrpVal >= -145);
    int bars = rawBars >= 0 ? rawBars.clamp(0, 5) : 0;
    int sigPct = bars * 20;
    if (rsrpVal < -40 && rsrpVal >= -145) {
      sigPct = (((rsrpVal + 122) / 47.0) * 100).round().clamp(5, 100);
      if (bars == 0) bars = ((sigPct / 20.0).ceil()).clamp(1, 5);
    }

    String rawBand =
        _pickStr(data, ['wan_active_band', 'lte_ca_pcell_band', 'lte_band']);
    if (rawBand.isNotEmpty && !rawBand.toUpperCase().startsWith('B')) {
      final numPart = rawBand.replaceAll(RegExp(r'[^0-9]'), '');
      if (numPart.isNotEmpty) rawBand = 'B$numPart';
    }

    final aclRaw = (data['ACL_mac_list'] ?? '').toString();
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

    final connCount = devices.where((d) => d.isConnected && !d.isBlocked).isNotEmpty
        ? devices.where((d) => d.isConnected && !d.isBlocked).length
        : _toInt(data['sta_count'], 0);

    final netRaw = (data['network_type'] ?? '').toString().toUpperCase();
    final netType = netRaw.isEmpty
        ? (rawBand.isNotEmpty ? '4G' : '')
        : (netRaw.contains('3G') || netRaw.contains('WCDMA') ? '3G' : '4G');

    final imei = _pickStr(data, ['imei', 'IMEI']);
    final iccid = _pickStr(data, ['sim_iccid', 'iccid', 'ICCID']);
    final imsi = _pickStr(data, ['sim_imsi', 'imsi', 'IMSI']);
    final modemNum = ModemStatus.extractFirstValidNumber(
      [
        (data['msisdn'] ?? '').toString(),
        (data['LocalNumber'] ?? '').toString(),
        (data['sim_msisdn'] ?? '').toString(),
      ],
      imei: imei,
      iccid: iccid,
      imsi: imsi,
    );

    final ssid = _pickStr(data, ['SSID1', 'm_SSID']);
    final rawPsk = _pickStr(data, ['WPAPSK1']);
    final encodedPsk = _pickStr(data, ['WPAPSK1_encode']);
    final wifiPass =
        rawPsk.isNotEmpty ? rawPsk : _decodeMaybeBase64(encodedPsk);
    final wanIp = _pickStr(data, ['wan_ipaddr']);
    final pppLow = (data['ppp_status'] ?? '').toString().toLowerCase();
    final wanConn = pppLow.contains('connect') && !pppLow.contains('disconnect') ||
        (wanIp.isNotEmpty && wanIp != '0.0.0.0' && wanIp != '-');

    return ModemStatus(
      hasBattery: hasBat,
      batteryPercent: batPct,
      isCharging: charging,
      rxBytes: rx,
      txBytes: tx,
      totalBytes: rx + tx,
      rxRateBps: rxRate,
      txRateBps: txRate,
      uptimeSeconds: uptime,
      networkType: netType,
      operatorName: (data['network_provider'] ?? '').toString(),
      signalBars: bars,
      signalPercent: sigPct,
      band: rawBand,
      rsrp: rsrpStr.isNotEmpty ? '$rsrpStr dBm' : '-',
      rsrq: rsrqStr.isNotEmpty ? '$rsrqStr dB' : '-',
      sinr: sinrStr.isNotEmpty ? '$sinrStr dB' : '-',
      rssi: rssiStr.isNotEmpty ? '$rssiStr dBm' : '-',
      pci: _pickStr(data, ['lte_pci']).isNotEmpty ? data['lte_pci'].toString() : '-',
      cellId: _pickStr(data, ['cell_id']).isNotEmpty ? data['cell_id'].toString() : '-',
      wanConnected: wanConn,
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
          ? data['lan_ipaddr'].toString()
          : gatewayIp,
      macAddress: _pickStr(data, ['mac_address']).isNotEmpty
          ? data['mac_address'].toString()
          : '-',
      imei: imei.isEmpty ? '-' : imei,
      iccid: iccid.isEmpty ? '-' : iccid,
      imsi: imsi.isEmpty ? '-' : imsi,
      softwareVersion: _pickStr(data, ['wa_inner_version']).isNotEmpty
          ? data['wa_inner_version'].toString()
          : '-',
      hardwareVersion: _pickStr(data, ['hardware_version']).isNotEmpty
          ? data['hardware_version'].toString()
          : '-',
      ssid: ssid,
      wifiPassword: wifiPass,
      isHiddenSsid: (data['HideSSID'] ?? '0').toString() == '1',
      securityMode: (data['AuthMode'] ?? 'WPA2PSK').toString(),
      maxClients: _toInt(data['MAX_Access_num'], 10),
      connectedDevicesCount: connCount,
      adminUsername: _username,
      adminPassword: _password,
      devices: devices,
      blockedMacs: blockedMacs,
      capabilities: ModemCapabilities(
        hasBattery: hasBat,
        hasDataUsage: data.containsKey('realtime_rx_bytes') ||
            data.containsKey('realtime_tx_bytes') ||
            rx > 0 ||
            tx > 0,
        hasUptime: uptime > 0,
        hasSignalMetrics: hasSignal,
        hasConnectedDevices:
            devices.isNotEmpty || data.containsKey('sta_count'),
        hasBandLock: true,
        hasSpeedLimit: false,
        hasWifiEdit: ssid.isNotEmpty ||
            data.containsKey('SSID1') ||
            data.containsKey('m_SSID'),
        hasMaxClients: data.containsKey('MAX_Access_num'),
        hasHideSsid: ssid.isNotEmpty || data.containsKey('HideSSID'),
        hasLcdQrToggle: false,
        hasDeviceBlock: data.containsKey('ACL_mode') ||
            data.containsKey('ACL_mac_list') ||
            devData.isNotEmpty,
        hasDeviceRename: devData.isNotEmpty,
        hasReboot: true,
        hasPowerOff: hasBat,
        hasAdminPassword: true,
        hasSms: true,
      ),
    );
  }

  @override
  Future<bool> updateWifi({
    required String ssid,
    required String password,
    required bool hideSsid,
    required int maxClients,
  }) async {
    return _setCmd({
      'goformId': 'SET_WIFI_INFO',
      'SSID1': ssid,
      'm_SSID': ssid,
      'WPAPSK1': password,
      'WPAPSK1_encode': base64Encode(utf8.encode(password)),
      'HideSSID': hideSsid ? '1' : '0',
      'MAX_Access_num': '$maxClients',
      'AuthMode': 'WPA2PSK',
      'EncrypType': 'AES',
    });
  }

  @override
  Future<bool> setBandConfig({
    required bool manualMode,
    required String networkMode,
    required List<String> bands,
  }) async {
    if (!manualMode || bands.isEmpty) {
      return _setCmd({
        'goformId': 'SET_NETWORK_MODE',
        'network_mode': networkMode == '4g_only' ? 'Only_LTE' : 'NETWORK_auto',
      });
    }
    int mask = 0;
    for (final b in bands) {
      final num = int.tryParse(b.toUpperCase().replaceAll('B', '').trim());
      if (num != null && num >= 1 && num <= 44) {
        mask |= (1 << (num - 1));
      }
    }
    return _setCmd({
      'goformId': 'BAND_SELECT',
      'is_gw_band': '0',
      'gw_band_mask': '0',
      'is_lte_band': '1',
      'lte_band_mask': '0x${mask.toRadixString(16)}',
    });
  }

  @override
  Future<bool> setSpeedLimit({
    required bool enabled,
    required int downloadMbps,
    required int uploadMbps,
  }) async =>
      false;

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
        'http://$gatewayIp$_getPath?isTest=false&cmd=sms_data_total&page=0&data_per_page=20&mem_store=1&tags=10&order_by=order+by+id+desc&_=$ts',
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
}
