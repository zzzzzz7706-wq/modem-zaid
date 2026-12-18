import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../../models/modem_models.dart';
import '../modem_detector.dart';
import 'modem_adapter.dart';

/// Full-featured adapter for Tozed Kangwei / ZLT / Star Speed / Olax / SAM / Vortex
/// modems running JSON or Lua CGI over `/cgi-bin/http.cgi`, `/cgi-bin/lua.cgi`, or `/cgi-bin/mycgi.cgi`
/// (ZLT S10G, S25a, M30, M30S, M60m, M90M, M90 Pro, P25, P28, X21, X28, T30).
class TozedZltAdapter extends ModemAdapter {
  @override
  final String gatewayIp;

  @override
  final String localClientIp;

  final String endpointPath;
  final String modelHint;
  final String preferredEncoding;

  late final http.Client _client =
      ModemDetector.createLanHttpClient(localClientIp);

  String _username = 'admin';
  String _password = 'admin';
  String _sessionId = '';
  String _token = '';
  String _cookie = '';
  bool _usesStringCmd = false;

  TozedZltAdapter({
    required this.gatewayIp,
    required this.localClientIp,
    this.endpointPath = '/cgi-bin/http.cgi',
    this.modelHint = 'ZLT / Tozed 4G',
    this.preferredEncoding = '',
  });

  @override
  ModemFamily get family => ModemFamily.tozedZlt;

  @override
  String get protocolName => endpointPath.contains('lua.cgi')
      ? 'Tozed / ZLT (Lua CGI)'
      : 'Tozed / ZLT (HTTP CGI)';

  String get _url => 'http://$gatewayIp$endpointPath';

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=UTF-8',
        'Referer': 'http://$gatewayIp/',
        'Origin': 'http://$gatewayIp',
        'X-Requested-With': 'XMLHttpRequest',
        if (_cookie.isNotEmpty) 'Cookie': _cookie,
      };

  void _saveCookies(Map<String, String> headers) {
    final sc = headers['set-cookie'];
    if (sc == null || sc.isEmpty) return;
    final parts = sc
        .split(RegExp(r',(?=[^;]+=[^;]+)'))
        .map((c) => c.split(';').first.trim())
        .where((s) => s.contains('='))
        .toList();
    if (parts.isNotEmpty) _cookie = parts.join('; ');
  }

  static String _md5Lower(String s) =>
      md5.convert(utf8.encode(s)).toString().toLowerCase();

  static String _sha256Lower(String s) =>
      sha256.convert(utf8.encode(s)).toString().toLowerCase();

  static String _sha256Upper(String s) =>
      sha256.convert(utf8.encode(s)).toString().toUpperCase();

  Future<Map<String, dynamic>?> _callRawPayload(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await _client
          .post(Uri.parse(_url), headers: _headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 5));
      _saveCookies(res.headers);
      final body = utf8.decode(res.bodyBytes, allowMalformed: true).trim();
      final idx = body.indexOf('{');
      final end = body.lastIndexOf('}');
      if (idx == -1 || end <= idx) return null;
      final decoded = jsonDecode(body.substring(idx, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>?> _call(
    dynamic cmd, {
    String method = 'GET',
    Map<String, dynamic> extra = const {},
  }) async {
    return _callRawPayload({
      'cmd': cmd,
      'method': method,
      if (_sessionId.isNotEmpty) 'sessionId': _sessionId,
      if (_token.isNotEmpty) 'token': _token,
      ...extra,
    });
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

  static int _pickInt(Map<String, dynamic> map, List<String> keys, [int def = 0]) {
    final s = _pickStr(map, keys).replaceAll(RegExp(r'[^0-9\-]'), '');
    if (s.isEmpty || s == '-') return def;
    return int.tryParse(s) ?? def;
  }

  static Map<String, dynamic> _flattenData(Map<String, dynamic>? resp) {
    if (resp == null) return const {};
    final out = <String, dynamic>{...resp};
    for (final key in ['data', 'result', 'info', 'body']) {
      final inner = resp[key];
      if (inner is Map) {
        inner.forEach((k, v) => out[k.toString()] = v);
      }
    }
    return out;
  }

  @override
  Future<LoginOutcome> loginWithOutcome(String username, String password) async {
    _username = username.trim().isEmpty ? 'admin' : username.trim();
    _password = password;
    _sessionId = '';
    _token = '';
    _usesStringCmd = false;

    bool reached = false;

    // 1. Pre-fetch Tozed Two-Step Challenge Token (`cmd: 232`, `cmd: 99`, or `cmd: 100 GET`)
    String challengeToken = '';
    String preSid = '';
    for (final preCmd in [232, 100, 99]) {
      final pre = await _call(preCmd, method: 'GET');
      if (pre != null) {
        reached = true;
        final flat = _flattenData(pre);
        final tok = _pickStr(flat, ['token', 'seed', 'challenge', 'rand', 'nonce']);
        final sid = _pickStr(flat, ['sessionId', 'session_id', 'sid']);
        if (tok.isNotEmpty && challengeToken.isEmpty) challengeToken = tok;
        if (sid.isNotEmpty && preSid.isEmpty) preSid = sid;
        if (challengeToken.isNotEmpty) break;
      }
    }

    final passB64 = base64Encode(utf8.encode(_password));
    final passMd5 = _md5Lower(_password);
    final passSha = _sha256Lower(_password);
    final passShaUp = _sha256Upper(_password);

    final encodedList = <String>[
      // Challenge-salted hashes used by ZLT S25a / M90 Pro / X21 / X28 / P28
      if (challengeToken.isNotEmpty) ...[
        _sha256Lower('$passSha$challengeToken'),
        _sha256Upper('$passShaUp$challengeToken'),
        _sha256Lower('$_password$challengeToken'),
        _sha256Lower('$challengeToken$_password'),
        _md5Lower('$passMd5$challengeToken'),
        _md5Lower('$_password$challengeToken'),
        _md5Lower('$_username:$_password:$challengeToken'),
      ],
      if (preferredEncoding == 'base64') passB64,
      if (preferredEncoding == 'md5_lower') passMd5,
      if (preferredEncoding == 'sha256_lower') passSha,
      if (preferredEncoding == 'sha256_upper') passShaUp,
      passSha,
      passMd5,
      passB64,
      _password,
      passShaUp,
    ].toSet().toList();

    // 2. Try Numeric Tozed `cmd: 100` (and `cmd: 233`) POST Login
    for (final loginCmd in [100, if (challengeToken.isNotEmpty) 233]) {
      for (final enc in encodedList) {
        final resp = await _call(
          loginCmd,
          method: 'POST',
          extra: {
            'cmdId': 'LOGIN',
            'username': _username,
            'tz_account': _username,
            'user': _username,
            'passwd': enc,
            'password': enc,
            'sessionId': preSid,
            if (challengeToken.isNotEmpty) 'token': challengeToken,
            'isAutoUpgrade': '0',
          },
        );
        if (resp == null) continue;
        reached = true;
        final flat = _flattenData(resp);
        final sid = _pickStr(flat, ['sessionId', 'session_id', 'sid']);
        final tok = _pickStr(flat, ['token', 'auth_token']);
        final failFlag = resp['success'] == false ||
            flat['login_fail'] != null ||
            resp['result'] == 1 ||
            resp['result'] == '1' ||
            resp['result'] == -1 ||
            resp['errCode'] != null && resp['errCode'].toString() != '0' ||
            (resp['error'] ?? '').toString().isNotEmpty;
        final okFlag = !failFlag &&
            (resp['success'] == true ||
                resp['result'] == 0 ||
                resp['result'] == '0' ||
                resp['errCode'] == 0 ||
                resp['status'] == 'ok' ||
                (resp['message'] ?? '').toString().toUpperCase() == 'OK');
        if (!failFlag && (sid.isNotEmpty || (okFlag && tok.isNotEmpty))) {
          _sessionId = sid.isNotEmpty ? sid : preSid;
          _token = tok;
          return const LoginOutcome(success: true);
        }
        if (okFlag) {
          _sessionId = preSid;
          final check = await _call(1) ?? await _call(16) ?? await _call(0);
          if (check != null && _flattenData(check).length > 2) {
            return const LoginOutcome(success: true);
          }
        }
      }
    }

    // 3. Fallback for Lua CGI / MyCGI string-command ZLT firmwares (`M30`, `M60m`, `S10G`)
    for (final enc in [passMd5, passB64, _password, passSha]) {
      for (final strPayload in <Map<String, dynamic>>[
        {
          'cmd': 'login',
          'username': _username,
          'password': enc,
          'passwd': enc,
        },
        {
          'm': 'login',
          'a': 'login',
          'username': _username,
          'password': enc,
        },
        {
          'act': 'ACT_LOGIN',
          'username': _username,
          'password': enc,
        },
      ]) {
        final resp = await _callRawPayload(strPayload);
        if (resp == null) continue;
        reached = true;
        final flat = _flattenData(resp);
        final sid = _pickStr(flat, ['sessionId', 'session_id', 'token', 'sid']);
        final ok = resp['success'] == true ||
            resp['result'] == 0 ||
            resp['result'] == '0' ||
            resp['ret'] == 0 ||
            sid.isNotEmpty;
        if (ok && resp['success'] != false) {
          _usesStringCmd = true;
          if (sid.isNotEmpty) _sessionId = sid;
          return const LoginOutcome(success: true);
        }
      }

      // Form-urlencoded POST fallback on mycgi.cgi / lua.cgi
      try {
        final formRes = await _client
            .post(
              Uri.parse(_url),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Referer': 'http://$gatewayIp/',
                if (_cookie.isNotEmpty) 'Cookie': _cookie,
              },
              body:
                  'cmd=login&username=${Uri.encodeQueryComponent(_username)}&password=${Uri.encodeQueryComponent(enc)}&passwd=${Uri.encodeQueryComponent(enc)}',
            )
            .timeout(const Duration(seconds: 4));
        _saveCookies(formRes.headers);
        final txt = utf8.decode(formRes.bodyBytes, allowMalformed: true).trim();
        if (txt.startsWith('{')) {
          reached = true;
          final map = jsonDecode(txt) as Map<String, dynamic>;
          final sid = _pickStr(_flattenData(map), ['sessionId', 'token', 'sid']);
          if (sid.isNotEmpty || map['result'] == 0 || map['success'] == true) {
            _usesStringCmd = true;
            if (sid.isNotEmpty) _sessionId = sid;
            return const LoginOutcome(success: true);
          }
        }
      } catch (_) {}
    }

    if (!reached) {
      return LoginOutcome(
        success: false,
        wrongCredentials: false,
        message: 'تعذر الوصول إلى المودم ($gatewayIp) عبر الواي فاي.',
      );
    }
    return const LoginOutcome(
      success: false,
      wrongCredentials: true,
      message: 'اسم المستخدم أو كلمة المرور غير صحيحة.',
    );
  }

  @override
  Future<void> logout() async {
    if (_usesStringCmd) {
      await _call('logout', method: 'POST');
    } else {
      await _call(101, method: 'POST', extra: {'action': 'logout'});
    }
    _sessionId = '';
    _token = '';
    _cookie = '';
  }

  @override
  Future<ModemStatus> fetchStatus({bool forceFullRefresh = false}) async {
    final results = _usesStringCmd
        ? await Future.wait([
            _call('get_status'),
            _call('get_device_info'),
            _call('get_wifi'),
            _call('get_clients'),
          ])
        : await Future.wait([
            _call(1),   // Network / Signal / Battery / WAN
            _call(16),  // Device Info (IMEI/ICCID/Model/FW)
            _call(2),   // Wi-Fi 2.4G / 5G Settings
            _call(3),   // Connected Devices
            _call(13),  // APN & Cellular Settings
          ]);

    if (results.every((r) => r == null)) {
      throw SocketException('انقطع الاتصال بالمودم ($gatewayIp)');
    }

    final merged = <String, dynamic>{};
    for (final r in results) {
      merged.addAll(_flattenData(r));
    }

    if (_pickStr(merged, ['SSID', 'ssid', 'wifi_ssid', 'SSID1']).isEmpty &&
        !_usesStringCmd) {
      final extra = await Future.wait([_call(102), _call(0)]);
      for (final r in extra) {
        merged.addAll(_flattenData(r));
      }
    }

    final model = _pickStr(merged, [
      'device_name',
      'model_name',
      'model',
      'board_type',
      'product_name',
      'tz_device_model',
    ]);
    final imei = _pickStr(merged, ['imei', 'IMEI', 'modem_imei', 'tz_imei']);
    final iccid = _pickStr(merged, ['iccid', 'ICCID', 'sim_iccid', 'tz_iccid']);
    final imsi = _pickStr(merged, ['imsi', 'IMSI', 'sim_imsi', 'tz_imsi']);
    final msisdn = ModemStatus.extractFirstValidNumber(
      [
        _pickStr(merged, ['msisdn', 'MSISDN', 'phone_number', 'mdn', 'sim_num']),
      ],
      imei: imei,
      iccid: iccid,
      imsi: imsi,
    );

    final rsrpStr = _pickStr(merged, ['rsrp', 'RSRP', 'lte_rsrp', 'signal_rsrp']);
    final rsrqStr = _pickStr(merged, ['rsrq', 'RSRQ', 'lte_rsrq']);
    final sinrStr = _pickStr(merged, ['sinr', 'SINR', 'snr', 'lte_snr']);
    final rssiStr = _pickStr(merged, ['rssi', 'RSSI', 'lte_rssi']);
    final pciStr = _pickStr(merged, ['pci', 'PCI', 'lte_pci']);
    final cellIdStr = _pickStr(merged, ['cell_id', 'cellId', 'cellid', 'eci']);
    var bandRaw = _pickStr(merged, ['band', 'lte_band', 'active_band', 'band_info']);
    if (bandRaw.isNotEmpty && !bandRaw.toUpperCase().startsWith('B')) {
      final n = bandRaw.replaceAll(RegExp(r'[^0-9]'), '');
      if (n.isNotEmpty) bandRaw = 'B$n';
    }
    final operatorName =
        _pickStr(merged, ['operator', 'network_provider', 'spn', 'plmn_name']);
    final netType = _pickStr(merged, ['network_type', 'sys_mode', 'rat']);

    int sigBars =
        _pickInt(merged, ['signal_lvl', 'signalbar', 'signal_bars', 'rssi_level'], -1);
    int sigPct = 0;
    final rsrpVal = int.tryParse(rsrpStr.replaceAll(RegExp(r'[^0-9\-]'), ''));
    final hasSignal =
        sigBars >= 0 || (rsrpVal != null && rsrpVal < -40 && rsrpVal >= -145);
    if (rsrpVal != null && rsrpVal < -40 && rsrpVal >= -145) {
      sigPct = (((rsrpVal + 125) / 50.0) * 100).round().clamp(5, 100);
      if (sigBars <= 0) sigBars = (sigPct / 20).ceil().clamp(1, 5);
    } else if (sigBars > 0) {
      sigPct = (sigBars * 20).clamp(0, 100);
    }
    if (sigBars < 0) sigBars = 0;

    final batRaw = _pickStr(
        merged, ['battery_vol_percent', 'battery_percent', 'battery_pers', 'bat_cap', 'battery']);
    final hasBat = batRaw.isNotEmpty;
    int batPct = 0;
    if (hasBat) {
      final v = int.tryParse(batRaw.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      batPct = (batRaw == merged['battery_pers']?.toString() && v <= 4)
          ? (v == 0 ? 10 : v * 25)
          : v.clamp(0, 100);
    }
    final charging =
        _pickStr(merged, ['battery_charging', 'chg_state', 'charging']) == '1';

    final rxBytes =
        _pickInt(merged, ['rx_bytes', 'realtime_rx_bytes', 'total_rx_bytes']);
    final txBytes =
        _pickInt(merged, ['tx_bytes', 'realtime_tx_bytes', 'total_tx_bytes']);
    final mRx = _pickInt(merged, ['monthly_rx_bytes', 'month_rx']);
    final mTx = _pickInt(merged, ['monthly_tx_bytes', 'month_tx']);
    final rxRate = _pickInt(merged, ['rx_speed', 'rx_rate', 'realtime_rx_thrpt']);
    final txRate = _pickInt(merged, ['tx_speed', 'tx_rate', 'realtime_tx_thrpt']);
    final uptimeStr = _pickStr(merged, ['uptime', 'realtime_time', 'sys_uptime']);
    final uptime = _pickInt(merged, ['uptime', 'realtime_time', 'sys_uptime'], 0);
    final hasRealData = merged.containsKey('rx_bytes') ||
        merged.containsKey('realtime_rx_bytes') ||
        merged.containsKey('total_rx_bytes') ||
        rxBytes > 0 ||
        txBytes > 0;

    final ssid = _pickStr(merged, ['ssid', 'SSID', 'wifi_ssid', 'SSID1']);
    final wifiPass = _pickStr(
        merged, ['key', 'wifi_password', 'passwd_2g', 'wpa_key', 'passphrase']);
    final ssid5 = _pickStr(merged, ['ssid_5g', 'SSID_5G', 'm_SSID', 'wifi_ssid_5g']);
    final wifiPass5 = _pickStr(merged, ['key_5g', 'passwd_5g', 'm_WPAPSK1']);
    final hiddenStr = _pickStr(merged, ['hide_ssid', 'broadcast', 'wifi_hide']);
    final isHidden = hiddenStr == '1' || hiddenStr.toLowerCase() == 'true';
    final maxClients = _pickInt(merged, ['max_clients', 'max_sta', 'wifi_max_num'], 0);

    final wanIp = _pickStr(merged, ['wan_ip', 'wanIp', 'ipv4_addr', 'ip_addr']);
    final apnName = _pickStr(merged, ['apn', 'wan_apn', 'apn_name', 'tz_apn']);
    final mac = _pickStr(merged, ['mac', 'lan_mac', 'wifi_mac', 'mac_addr']);
    final fw =
        _pickStr(merged, ['fw_version', 'software_version', 'sw_version', 'version']);
    final hw = _pickStr(merged, ['hw_version', 'hardware_version']);

    final devices = <ConnectedDevice>[];
    final rawDevList = merged['device_list'] ??
        merged['sta_list'] ??
        merged['dhcp_list'] ??
        merged['clients'] ??
        results[3]?['data'];
    if (rawDevList is List) {
      for (var i = 0; i < rawDevList.length; i++) {
        final item = rawDevList[i];
        if (item is Map) {
          final ip =
              (item['ip'] ?? item['ip_addr'] ?? item['ipAddress'] ?? '').toString();
          final dMac = (item['mac'] ?? item['mac_addr'] ?? item['macAddress'] ?? '')
              .toString()
              .toUpperCase();
          final name = (item['hostname'] ??
                  item['name'] ??
                  item['device_name'] ??
                  'جهاز متصل')
              .toString()
              .trim();
          devices.add(
            ConnectedDevice(
              index: i,
              name: name.isEmpty ? 'جهاز ${i + 1}' : name,
              ipAddress: ip,
              macAddress: dMac,
              isCurrentDevice: ip.isNotEmpty && ip == localClientIp,
            ),
          );
        }
      }
    }

    final connCount = devices.isNotEmpty
        ? devices.length
        : _pickInt(merged, ['client_num', 'sta_count', 'wifi_user_num'], 0);
    final wanConn = (wanIp.isNotEmpty && wanIp != '0.0.0.0' && wanIp != '-') ||
        _pickStr(merged, ['connect_status', 'wan_state', 'ppp_status'])
            .toLowerCase()
            .contains('connect');

    return ModemStatus(
      hasBattery: hasBat,
      batteryPercent: batPct,
      isCharging: charging,
      rxBytes: rxBytes,
      txBytes: txBytes,
      totalBytes: rxBytes + txBytes,
      monthlyRxBytes: mRx,
      monthlyTxBytes: mTx,
      rxRateBps: rxRate,
      txRateBps: txRate,
      uptimeSeconds: uptime,
      networkType: netType.isEmpty ? (bandRaw.isNotEmpty ? '4G' : '') : netType,
      operatorName: operatorName,
      signalBars: sigBars.clamp(0, 5),
      signalPercent: sigPct,
      band: bandRaw,
      rsrp: rsrpStr.isEmpty ? '-' : (rsrpStr.contains('dBm') ? rsrpStr : '$rsrpStr dBm'),
      rsrq: rsrqStr.isEmpty ? '-' : (rsrqStr.contains('dB') ? rsrqStr : '$rsrqStr dB'),
      sinr: sinrStr.isEmpty ? '-' : (sinrStr.contains('dB') ? sinrStr : '$sinrStr dB'),
      rssi: rssiStr.isEmpty ? '-' : (rssiStr.contains('dBm') ? rssiStr : '$rssiStr dBm'),
      pci: pciStr.isEmpty ? '-' : pciStr,
      cellId: cellIdStr.isEmpty ? '-' : cellIdStr,
      wanConnected: wanConn,
      apnName: apnName,
      modemPhoneNumber: msisdn,
      deviceModel: model.isNotEmpty ? model : modelHint,
      wanIp: wanIp.isEmpty ? '-' : wanIp,
      lanIp: gatewayIp,
      macAddress: mac.isEmpty ? '-' : mac,
      imei: imei.isEmpty ? '-' : imei,
      iccid: iccid.isEmpty ? '-' : iccid,
      imsi: imsi.isEmpty ? '-' : imsi,
      softwareVersion: fw.isEmpty ? '-' : fw,
      hardwareVersion: hw.isEmpty ? '-' : hw,
      ssid: ssid,
      wifiPassword: wifiPass,
      isHiddenSsid: isHidden,
      maxClients: maxClients >= 2 ? maxClients : 10,
      ssid5g: ssid5 != ssid ? ssid5 : '',
      wifiPassword5g: wifiPass5.isNotEmpty ? wifiPass5 : wifiPass,
      wifi5gEnabled: ssid5.isNotEmpty && ssid5 != ssid,
      connectedDevicesCount: connCount,
      adminUsername: _username,
      adminPassword: _password,
      devices: devices,
      capabilities: ModemCapabilities(
        hasBattery: hasBat,
        hasDataUsage: hasRealData,
        hasUptime: uptimeStr.isNotEmpty && uptime > 0,
        hasSignalMetrics: hasSignal,
        hasConnectedDevices: devices.isNotEmpty ||
            merged.containsKey('client_num') ||
            merged.containsKey('sta_count'),
        hasCellularSwitch: true,
        hasBandLock: !_usesStringCmd,
        hasApnSettings: true,
        hasTrafficClear: hasRealData,
        hasWifiEdit: ssid.isNotEmpty,
        hasDualBandWifi: ssid5.isNotEmpty && ssid5 != ssid,
        hasMaxClients: maxClients >= 2,
        hasHideSsid: hiddenStr.isNotEmpty,
        hasDeviceBlock: rawDevList is List || merged.containsKey('mac_filter_list'),
        hasReboot: true,
        hasPowerOff: hasBat,
        hasAdminPassword: true,
        hasSms: true,
        hasSmsSend: !_usesStringCmd,
      ),
    );
  }

  @override
  Future<bool> toggleMobileData(bool enable) async {
    final resp = await _call(
      14,
      method: 'POST',
      extra: {
        'connect': enable ? '1' : '0',
        'dial_mode': enable ? 'auto' : 'manual',
        'action': enable ? 'connect' : 'disconnect',
      },
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<bool> setApnConfig({
    required String apn,
    String username = '',
    String password = '',
  }) async {
    final resp = await _call(
      13,
      method: 'POST',
      extra: {
        'apn': apn,
        'wan_apn': apn,
        'username': username,
        'password': password,
      },
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<bool> clearTrafficStats() async {
    final resp = await _call(
      21,
      method: 'POST',
      extra: {'action': 'clear', 'clear_traffic': '1'},
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<bool> updateWifi({
    required String ssid,
    required String password,
    required bool hideSsid,
    required int maxClients,
  }) async {
    final resp = await _call(
      _usesStringCmd ? 'set_wifi' : 2,
      method: 'POST',
      extra: {
        'ssid': ssid,
        'SSID': ssid,
        if (password.isNotEmpty) 'key': password,
        if (password.isNotEmpty) 'wifi_password': password,
        'hide_ssid': hideSsid ? '1' : '0',
        'broadcast': hideSsid ? '0' : '1',
        'max_clients': '$maxClients',
      },
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<bool> updateWifi5g({
    required String ssid,
    required String password,
    required bool hideSsid,
    required int maxClients,
    bool enabled = true,
  }) async {
    final resp = await _call(
      2,
      method: 'POST',
      extra: {
        'ssid_5g': ssid,
        'SSID_5G': ssid,
        if (password.isNotEmpty) 'key_5g': password,
        if (password.isNotEmpty) 'passwd_5g': password,
        'hide_ssid_5g': hideSsid ? '1' : '0',
        'wifi_5g_enable': enabled ? '1' : '0',
      },
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<bool> setBandConfig({
    required bool manualMode,
    required String networkMode,
    required List<String> bands,
  }) async {
    final cleanBands = bands
        .map((b) => b.toUpperCase().replaceAll('B', '').trim())
        .where((b) => b.isNotEmpty)
        .toList();
    int mask = 0;
    for (final b in cleanBands) {
      final n = int.tryParse(b);
      if (n != null && n >= 1 && n <= 44) mask |= (1 << (n - 1));
    }
    final resp = await _call(
      166,
      method: 'POST',
      extra: {
        'network_mode': networkMode == '4g_only'
            ? '4G'
            : (networkMode == '3g_only' ? '3G' : 'AUTO'),
        'band_mode': manualMode ? 'manual' : 'auto',
        'lte_band': manualMode ? cleanBands.join(',') : 'ALL',
        'band_mask': manualMode ? '0x${mask.toRadixString(16)}' : 'ALL',
      },
    );
    return resp != null && resp['success'] != false;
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
    final resp = await _call(
      34,
      method: 'POST',
      extra: {
        'action': 'add',
        'filter_mode': 'blacklist',
        'mac': macAddress.trim().toUpperCase(),
      },
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<bool> unblockMacAddress(String macAddress) async {
    final resp = await _call(
      34,
      method: 'POST',
      extra: {
        'action': 'del',
        'filter_mode': 'blacklist',
        'mac': macAddress.trim().toUpperCase(),
      },
    );
    return resp != null && resp['success'] != false;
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
  }) async =>
      false;

  @override
  Future<bool> setLcdQrCode(bool visibleOnModemScreen) async => false;

  @override
  Future<bool> changeAdminPassword(String newPassword) async {
    final resp = await _call(
      103,
      method: 'POST',
      extra: {
        'username': _username,
        'old_passwd': _password,
        'new_passwd': newPassword,
        'password': newPassword,
      },
    );
    final ok = resp != null && resp['success'] != false;
    if (ok) _password = newPassword;
    return ok;
  }

  @override
  Future<bool> rebootModem() async {
    final resp = await _call(
      _usesStringCmd ? 'reboot' : 6,
      method: 'POST',
      extra: {'action': 'reboot'},
    );
    return resp != null;
  }

  @override
  Future<bool> powerOffModem() async {
    final resp = await _call(7, method: 'POST', extra: {'action': 'poweroff'});
    return resp != null && resp['success'] != false;
  }

  @override
  Future<List<SmsMessage>> fetchSmsInbox() async {
    final resp = await _call(11, method: 'GET', extra: {'page': 1, 'box': 0});
    if (resp == null) return [];
    final flat = _flattenData(resp);
    final list = flat['sms_list'] ?? flat['messages'] ?? resp['data'];
    if (list is List) {
      return [
        for (var i = 0; i < list.length; i++)
          if (list[i] is Map)
            SmsMessage(
              id: (list[i]['id'] ?? list[i]['index'] ?? '$i').toString(),
              sender: (list[i]['number'] ?? list[i]['sender'] ?? 'غير معروف')
                  .toString(),
              content:
                  (list[i]['content'] ?? list[i]['text'] ?? '').toString(),
              timestamp:
                  (list[i]['date'] ?? list[i]['time'] ?? '').toString(),
              isUnread: (list[i]['status'] ?? list[i]['unread'] ?? '')
                      .toString() ==
                  '1',
            ),
      ];
    }
    return [];
  }

  @override
  Future<bool> sendSms({
    required String phoneNumber,
    required String message,
  }) async {
    final resp = await _call(
      12,
      method: 'POST',
      extra: {
        'number': phoneNumber,
        'content': message,
      },
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<bool> deleteSms(String id) async {
    final resp = await _call(
      12,
      method: 'POST',
      extra: {'action': 'delete', 'id': id},
    );
    return resp != null && resp['success'] != false;
  }

  @override
  Future<(bool, String)> unlockDeveloperMode() async {
    final r1 = await _call(
      219,
      method: 'POST',
      extra: {'adb_enable': '1', 'telnet_enable': '1', 'tz_adb': '1'},
    );
    final r2 = await _call(
      208,
      method: 'POST',
      extra: {'enable': '1', 'telnetd': '1'},
    );
    if ((r1 != null && r1['success'] != false) ||
        (r2 != null && r2['success'] != false)) {
      return (
        true,
        'تم إرسال أمر فتح منافذ المطورين (ADB / Telnet) لمودم ZLT/Tozed بنجاح.'
      );
    }
    return (false, 'رفض المودم تفعيل منفذ ADB/Telnet في هذا الإصدار.');
  }

  @override
  Future<(bool, String)> forceArabicLocale({
    String signature = 'تطوير زيد الريمي',
  }) async {
    final r = await _call(
      105,
      method: 'POST',
      extra: {'language': 'ar', 'tz_language': 'ar', 'lang': 'ar'},
    );
    if (r != null && r['success'] != false) {
      return (
        true,
        'تم حفظ اللغة العربية في إعدادات مودم ZLT/Tozed بنجاح!'
      );
    }
    return (
      false,
      'استخدم زر (واجهة المودم المعربة • $signature) لفتح صفحة المودم بالعربية الكاملة.'
    );
  }
}
