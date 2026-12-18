import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import '../../models/modem_models.dart';
import '../modem_detector.dart';
import 'modem_adapter.dart';

/// Adapter for Huawei / Brovi / Soyealink HiLink XML API routers
/// (B535, E5783, E5577, E5573, B310, B312, B315, B525, H122, etc. on 192.168.8.1).
class HuaweiHilinkAdapter extends ModemAdapter {
  @override
  final String gatewayIp;

  @override
  final String localClientIp;

  final String modelHint;
  late final http.Client _client =
      ModemDetector.createLanHttpClient(localClientIp);

  String _cookie = '';
  String _token = '';
  String _username = 'admin';
  String _password = 'admin';

  HuaweiHilinkAdapter({
    required this.gatewayIp,
    required this.localClientIp,
    this.modelHint = 'Huawei HiLink 4G',
  });

  @override
  ModemFamily get family => ModemFamily.huaweiHilink;

  @override
  String get protocolName => 'Huawei HiLink XML API';

  static String _findTag(XmlDocument? doc, String tag) {
    if (doc == null) return '';
    final els = doc.rootElement.findAllElements(tag);
    if (els.isEmpty) return '';
    return els.first.innerText.trim();
  }

  static int _toInt(String s, [int fallback = 0]) {
    if (s.isEmpty) return fallback;
    final clean = s.replaceAll(RegExp(r'[^0-9\-]'), '');
    return int.tryParse(clean) ?? fallback;
  }

  static Uint8List _hexToBytes(String hex) {
    final clean = hex.trim();
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static String _bytesToHex(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static Uint8List _pbkdf2Sha256(
      List<int> password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, password);
    final saltBlock = Uint8List(salt.length + 4)
      ..setRange(0, salt.length, salt)
      ..[salt.length] = 0
      ..[salt.length + 1] = 0
      ..[salt.length + 2] = 0
      ..[salt.length + 3] = 1;
    var u = Uint8List.fromList(hmac.convert(saltBlock).bytes);
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = Uint8List.fromList(hmac.convert(u).bytes);
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  Future<bool> _refreshSesTok() async {
    try {
      final res = await _client
          .get(
            Uri.parse('http://$gatewayIp/api/webserver/SesTokInfo'),
            headers: {if (_cookie.isNotEmpty) 'Cookie': _cookie},
          )
          .timeout(const Duration(seconds: 4));
      final sc = res.headers['set-cookie'];
      if (sc != null && sc.isNotEmpty) _cookie = sc.split(';').first;
      final raw = utf8.decode(res.bodyBytes, allowMalformed: true);
      if (raw.contains('SesInfo') || raw.contains('TokInfo')) {
        final doc = XmlDocument.parse(raw);
        final ses = _findTag(doc, 'SesInfo');
        final tok = _findTag(doc, 'TokInfo');
        if (ses.isNotEmpty) {
          _cookie = ses.contains('=') ? ses : 'SessionID=$ses';
        }
        if (tok.isNotEmpty) _token = tok;
        return true;
      }

      // Fallback for Huawei/Brovi CPEs (B535/E5783/B310/E5573) using /api/webserver/token
      final tokRes = await _client
          .get(
            Uri.parse('http://$gatewayIp/api/webserver/token'),
            headers: {if (_cookie.isNotEmpty) 'Cookie': _cookie},
          )
          .timeout(const Duration(seconds: 4));
      final sc2 = tokRes.headers['set-cookie'];
      if (sc2 != null && sc2.isNotEmpty) _cookie = sc2.split(';').first;
      final tokRaw = utf8.decode(tokRes.bodyBytes, allowMalformed: true);
      if (tokRaw.contains('<token>')) {
        final doc2 = XmlDocument.parse(tokRaw);
        final t = _findTag(doc2, 'token');
        if (t.isNotEmpty) {
          _token = t.length > 32 ? t.substring(t.length - 32) : t;
        }
        return true;
      }
      return res.statusCode > 0 && res.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  Future<XmlDocument?> _apiGet(String path) async {
    try {
      if (_cookie.isEmpty) await _refreshSesTok();
      final res = await _client.get(
        Uri.parse('http://$gatewayIp$path'),
        headers: {
          if (_cookie.isNotEmpty) 'Cookie': _cookie,
          if (_token.isNotEmpty) '__RequestVerificationToken': _token,
        },
      ).timeout(const Duration(seconds: 5));
      final sc = res.headers['set-cookie'];
      if (sc != null && sc.isNotEmpty) _cookie = sc.split(';').first;
      final tok = res.headers['__requestverificationtoken'];
      if (tok != null && tok.isNotEmpty) _token = tok;
      return XmlDocument.parse(utf8.decode(res.bodyBytes, allowMalformed: true));
    } catch (_) {
      return null;
    }
  }

  Future<bool> _apiPost(String path, String xmlBody) async {
    final body = await _apiPostRaw(path, xmlBody);
    return RegExp(r'<response>\s*OK\s*</response>', caseSensitive: false)
        .hasMatch(body);
  }

  /// Posts XML and returns the raw response body ('' on network failure).
  /// When [refreshToken] is false the caller already fetched a fresh token
  /// (required for login, whose password hash embeds that exact token).
  Future<String> _apiPostRaw(
    String path,
    String xmlBody, {
    bool refreshToken = true,
  }) async {
    try {
      if (refreshToken) await _refreshSesTok();
      final res = await _client
          .post(
            Uri.parse('http://$gatewayIp$path'),
            headers: {
              'Content-Type': 'application/xml; charset=UTF-8',
              'X-Requested-With': 'XMLHttpRequest',
              if (_cookie.isNotEmpty) 'Cookie': _cookie,
              if (_token.isNotEmpty) '__RequestVerificationToken': _token,
            },
            body: '<?xml version="1.0" encoding="UTF-8"?>$xmlBody',
          )
          .timeout(const Duration(seconds: 6));
      final sc = res.headers['set-cookie'];
      if (sc != null && sc.isNotEmpty) _cookie = sc.split(';').first;
      final tok = res.headers['__requestverificationtokenone'] ??
          res.headers['__requestverificationtoken'];
      if (tok != null && tok.isNotEmpty) _token = tok.split('#').first;
      return utf8.decode(res.bodyBytes, allowMalformed: true);
    } catch (_) {
      return '';
    }
  }

  /// Attempts Huawei SCRAM-SHA-256 login (`challenge_login` -> `authentication_login`)
  /// used on newer Huawei B535 / E5783 / Brovi / Soyealink firmwares.
  /// Returns `null` if the modem does not implement SCRAM (`challenge_login` unsupported).
  Future<(bool ok, String errorCode)?> _attemptScramLogin() async {
    try {
      await _refreshSesTok();
      final rnd = Random.secure();
      final nonceBytes = List<int>.generate(32, (_) => rnd.nextInt(256));
      final firstNonce = _bytesToHex(nonceBytes);

      final chRaw = await _apiPostRaw(
        '/api/user/challenge_login',
        '<request><username>$_username</username><firstnonce>$firstNonce</firstnonce><mode>1</mode></request>',
        refreshToken: false,
      );
      if (!chRaw.contains('<servernonce>') || !chRaw.contains('<salt>')) {
        return null;
      }
      final chDoc = XmlDocument.parse(chRaw);
      final saltHex = _findTag(chDoc, 'salt');
      final serverNonce = _findTag(chDoc, 'servernonce');
      final iter = _toInt(_findTag(chDoc, 'iterations'), 100);
      if (saltHex.isEmpty || serverNonce.isEmpty) return null;

      final saltedPwd = _pbkdf2Sha256(
        utf8.encode(_password),
        _hexToBytes(saltHex),
        iter.clamp(1, 20000),
      );
      // Huawei HiLink SCRAM quirk: key="Client Key", message=saltedPwd
      final clientKey = Hmac(sha256, utf8.encode('Client Key'))
          .convert(saltedPwd)
          .bytes;
      final storedKey = sha256.convert(clientKey).bytes;
      final authMsg = utf8.encode('$firstNonce,$serverNonce,$serverNonce');
      final signature = Hmac(sha256, authMsg).convert(storedKey).bytes;
      final proof = Uint8List(clientKey.length);
      for (var i = 0; i < clientKey.length; i++) {
        proof[i] = clientKey[i] ^ signature[i];
      }
      final proofHex = _bytesToHex(proof);

      final authRaw = await _apiPostRaw(
        '/api/user/authentication_login',
        '<request><clientproof>$proofHex</clientproof><finalnonce>$serverNonce</finalnonce></request>',
        refreshToken: false,
      );
      if (RegExp(r'<response>', caseSensitive: false).hasMatch(authRaw) &&
          !authRaw.contains('<error>')) {
        return (true, '');
      }
      final code =
          RegExp(r'<code>(\d+)</code>').firstMatch(authRaw)?.group(1) ?? '';
      return (false, code);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<LoginOutcome> loginWithOutcome(String username, String password) async {
    _username = username.trim().isEmpty ? 'admin' : username.trim();
    _password = password;
    final reachable = await _refreshSesTok();
    if (!reachable) {
      return LoginOutcome(
        success: false,
        wrongCredentials: false,
        message: 'تعذر الوصول إلى مودم هواوي ($gatewayIp).',
      );
    }

    // Some HiLink sticks/routers do not require any login at all.
    final hlDoc = await _apiGet('/api/user/hilink_login');
    if (_findTag(hlDoc, 'hilink_login') == '0') {
      return const LoginOutcome(success: true);
    }

    // Already logged in (session still valid)?
    final stateDoc = await _apiGet('/api/user/state-login');
    if (_findTag(stateDoc, 'State') == '0') {
      return const LoginOutcome(success: true);
    }

    // 1. Try modern SCRAM-SHA-256 first (Huawei B535 / E5783 / Brovi / Soyealink)
    // If router doesn't support SCRAM, `_attemptScramLogin` returns null without burning attempts.
    final scramRes = await _attemptScramLogin();
    if (scramRes != null) {
      final (ok, scramCode) = scramRes;
      if (ok || scramCode == '108003') {
        return const LoginOutcome(success: true);
      }
      if (scramCode.isNotEmpty) {
        if (scramCode == '108007' || scramCode == '108010') {
          return const LoginOutcome(
            success: false,
            wrongCredentials: false,
            message:
                'المودم أوقف الدخول مؤقتاً بسبب محاولات خاطئة كثيرة. انتظر بضع دقائق ثم حاول.',
          );
        }
        return const LoginOutcome(
          success: false,
          wrongCredentials: true,
          message: 'كلمة المرور غير صحيحة.',
        );
      }
    }

    final pwType = _findTag(stateDoc, 'password_type');
    final types = pwType == '0' ? const ['0', '4'] : const ['4', '0'];

    String lastCode = '';
    for (final t in types) {
      // Fresh token immediately before hashing – the hash embeds it.
      await _refreshSesTok();
      final String encoded;
      if (t == '4') {
        final passShaHex = sha256.convert(utf8.encode(_password)).toString();
        final passB64 = base64Encode(utf8.encode(passShaHex));
        final finalShaHex =
            sha256.convert(utf8.encode('$_username$passB64$_token')).toString();
        encoded = base64Encode(utf8.encode(finalShaHex));
      } else {
        encoded = base64Encode(utf8.encode(_password));
      }
      final body = await _apiPostRaw(
        '/api/user/login',
        '<request><Username>$_username</Username><Password>$encoded</Password><password_type>$t</password_type></request>',
        refreshToken: false,
      );
      if (body.isEmpty) continue;
      if (RegExp(r'<response>\s*OK\s*</response>', caseSensitive: false)
          .hasMatch(body)) {
        return const LoginOutcome(success: true);
      }
      final code = RegExp(r'<code>(\d+)</code>').firstMatch(body)?.group(1) ?? '';
      lastCode = code;
      if (code == '108003') {
        // Already logged in from another session – treat as success.
        return const LoginOutcome(success: true);
      }
      if (code == '108001' || code == '108002' || code == '108006' ||
          code == '108007' || code == '108010') {
        // Definitive answer – don't burn extra attempts (modem may lock).
        break;
      }
    }

    if (lastCode == '108001' || lastCode == '108002' || lastCode == '108006') {
      return const LoginOutcome(
        success: false,
        wrongCredentials: true,
        message: 'كلمة المرور غير صحيحة.',
      );
    }
    if (lastCode == '108007' || lastCode == '108010') {
      return const LoginOutcome(
        success: false,
        wrongCredentials: false,
        message: 'المودم أوقف الدخول مؤقتاً بسبب محاولات خاطئة كثيرة. انتظر بضع دقائق ثم حاول.',
      );
    }
    if (lastCode == '108009') {
      return const LoginOutcome(
        success: false,
        wrongCredentials: false,
        message: 'المودم مسجل الدخول من جهاز آخر حالياً. سجل الخروج منه ثم حاول.',
      );
    }
    return LoginOutcome(
      success: false,
      wrongCredentials: lastCode.isNotEmpty,
      message: lastCode.isNotEmpty
          ? 'رفض المودم تسجيل الدخول (رمز $lastCode). تأكد من كلمة المرور.'
          : 'تعذر إكمال تسجيل الدخول إلى مودم هواوي ($gatewayIp).',
    );
  }

  @override
  Future<void> logout() async {
    await _apiPost('/api/user/logout', '<request><Logout>1</Logout></request>');
  }

  List<String> _parseBlockedMacs(XmlDocument? macDoc) {
    if (macDoc == null) return [];
    final mode = _findTag(macDoc, 'WifiMacFilterStatus');
    if (mode != '2') return []; // 2 = Deny / Blacklist in HiLink
    final list = <String>[];
    for (int i = 0; i < 16; i++) {
      final m = _findTag(macDoc, 'WifiMacFilterMac$i').toUpperCase();
      if (m.isNotEmpty && !list.contains(m)) list.add(m);
    }
    return list;
  }

  @override
  Future<ModemStatus> fetchStatus({bool forceFullRefresh = false}) async {
    final monDoc = await _apiGet('/api/monitoring/status');
    if (monDoc == null) {
      throw SocketException('انقطع الاتصال بمودم هواوي ($gatewayIp)');
    }
    final sigDoc = await _apiGet('/api/device/signal');
    final trafDoc = await _apiGet('/api/monitoring/traffic-statistics');
    final infoDoc = await _apiGet('/api/device/information');
    final wlanDoc = await _apiGet('/api/wlan/basic-settings');
    final hostDoc = await _apiGet('/api/wlan/host-list');
    final plmnDoc = await _apiGet('/api/net/current-plmn');
    final macDoc = await _apiGet('/api/wlan/mac-filter');

    final hasBat = _findTag(monDoc, 'BatteryPercent').isNotEmpty;
    final batPct = hasBat
        ? _toInt(_findTag(monDoc, 'BatteryPercent'), 0).clamp(0, 100)
        : 0;
    final charging = _findTag(monDoc, 'BatteryStatus') == '1';

    final rx = _toInt(_findTag(trafDoc, 'CurrentDownload'));
    final tx = _toInt(_findTag(trafDoc, 'CurrentUpload'));
    final rxRate = _toInt(_findTag(trafDoc, 'CurrentDownloadRate'));
    final txRate = _toInt(_findTag(trafDoc, 'CurrentUploadRate'));
    final uptime = _toInt(_findTag(trafDoc, 'CurrentConnectTime'));

    final rawBars = _toInt(_findTag(monDoc, 'SignalIcon'), -1);
    final rsrp = _findTag(sigDoc, 'rsrp');
    final rsrq = _findTag(sigDoc, 'rsrq');
    final sinr = _findTag(sigDoc, 'sinr');
    final rssi = _findTag(sigDoc, 'rssi');
    final pci = _findTag(sigDoc, 'pci');
    final cellId = _findTag(sigDoc, 'cell_id');
    final bandNum = _findTag(sigDoc, 'band');
    final band =
        bandNum.isEmpty ? '' : 'B${bandNum.toUpperCase().replaceAll('B', '')}';

    final rsrpInt = _toInt(rsrp, 0);
    final hasSignal = rawBars >= 0 || (rsrpInt < -40 && rsrpInt >= -145);
    int bars = rawBars >= 0 ? rawBars.clamp(0, 5) : 0;
    int sigPct = bars * 20;
    if (rsrpInt < -40 && rsrpInt >= -145) {
      sigPct = (((rsrpInt + 122) / 47.0) * 100).round().clamp(5, 100);
      if (bars == 0) bars = ((sigPct / 20.0).ceil()).clamp(1, 5);
    }

    final blockedMacs = _parseBlockedMacs(macDoc);
    final devices = <ConnectedDevice>[];
    final seenMacs = <String>{};
    if (hostDoc != null) {
      int idx = 0;
      for (final h in hostDoc.rootElement.findAllElements('Host')) {
        final ipEls = h.findElements('IpAddress');
        final macEls = h.findElements('MacAddress');
        final nameEls = h.findElements('HostName');
        final stateEls = h.findElements('AssociatedSsid');
        final ip = ipEls.isEmpty ? '-' : ipEls.first.innerText.trim();
        final mac =
            macEls.isEmpty ? '' : macEls.first.innerText.trim().toUpperCase();
        final host =
            nameEls.isEmpty ? '' : nameEls.first.innerText.trim();
        if (mac.isNotEmpty && !seenMacs.contains(mac)) {
          seenMacs.add(mac);
          final isBlk = blockedMacs.contains(mac);
          final online = stateEls.isEmpty || stateEls.first.innerText.isNotEmpty;
          devices.add(
            ConnectedDevice(
              index: idx,
              name: host.isEmpty ? 'جهاز ${idx + 1}' : host,
              ipAddress: ip,
              macAddress: mac,
              isBlocked: isBlk,
              isConnected: online && !isBlk,
              isCurrentDevice: ip == localClientIp,
            ),
          );
          idx++;
        }
      }
    }

    for (final bm in blockedMacs) {
      if (!seenMacs.contains(bm)) {
        devices.add(
          ConnectedDevice(
            index: devices.length,
            name: 'جهاز محظور',
            ipAddress: 'محظور عبر MAC',
            macAddress: bm,
            isBlocked: true,
            isConnected: false,
          ),
        );
      }
    }

    final activeDevs = devices.where((d) => d.isConnected && !d.isBlocked).length;
    final connCount = activeDevs > 0
        ? activeDevs
        : _toInt(_findTag(monDoc, 'CurrentWifiUser'), 0);

    final imei = _findTag(infoDoc, 'Imei');
    final iccid = _findTag(infoDoc, 'Iccid');
    final imsi = _findTag(infoDoc, 'Imsi');
    final modemNum = ModemStatus.extractFirstValidNumber(
      [
        _findTag(infoDoc, 'Msisdn'),
        _findTag(monDoc, 'msisdn'),
      ],
      imei: imei,
      iccid: iccid,
      imsi: imsi,
    );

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
      networkType: '4G',
      operatorName: _findTag(plmnDoc, 'FullName'),
      signalBars: bars,
      signalPercent: sigPct,
      band: band,
      rsrp: rsrp.isEmpty ? '-' : rsrp,
      rsrq: rsrq.isEmpty ? '-' : rsrq,
      sinr: sinr.isEmpty ? '-' : sinr,
      rssi: rssi.isEmpty ? '-' : rssi,
      pci: pci.isEmpty ? '-' : pci,
      cellId: cellId.isEmpty ? '-' : cellId,
      wanConnected: _findTag(monDoc, 'ConnectionStatus') == '901',
      modemPhoneNumber: modemNum,
      deviceModel: _findTag(infoDoc, 'DeviceName').isEmpty
          ? modelHint
          : _findTag(infoDoc, 'DeviceName'),
      wanIp: _findTag(infoDoc, 'WanIPAddress').isEmpty
          ? '-'
          : _findTag(infoDoc, 'WanIPAddress'),
      lanIp: gatewayIp,
      macAddress: _findTag(infoDoc, 'MacAddress1').isEmpty
          ? '-'
          : _findTag(infoDoc, 'MacAddress1'),
      imei: imei.isEmpty ? '-' : imei,
      iccid: iccid.isEmpty ? '-' : iccid,
      imsi: imsi.isEmpty ? '-' : imsi,
      softwareVersion: _findTag(infoDoc, 'SoftwareVersion').isEmpty
          ? '-'
          : _findTag(infoDoc, 'SoftwareVersion'),
      hardwareVersion: _findTag(infoDoc, 'HardwareVersion').isEmpty
          ? '-'
          : _findTag(infoDoc, 'HardwareVersion'),
      ssid: _findTag(wlanDoc, 'WifiSsid'),
      wifiPassword: _findTag(wlanDoc, 'WifiWpaPreSharedKey'),
      isHiddenSsid: _findTag(wlanDoc, 'WifiHide') == '1',
      maxClients: _toInt(_findTag(monDoc, 'MaxWifiUser'), 10),
      connectedDevicesCount: connCount,
      adminUsername: _username,
      adminPassword: _password,
      devices: devices,
      blockedMacs: blockedMacs,
      capabilities: ModemCapabilities(
        hasBattery: hasBat,
        hasDataUsage: trafDoc != null,
        hasUptime: uptime > 0,
        hasSignalMetrics: hasSignal,
        hasConnectedDevices: hostDoc != null ||
            _findTag(monDoc, 'CurrentWifiUser').isNotEmpty,
        hasBandLock: true,
        hasSpeedLimit: false,
        hasWifiEdit: wlanDoc != null,
        hasMaxClients: _findTag(monDoc, 'MaxWifiUser').isNotEmpty,
        hasHideSsid: wlanDoc != null,
        hasLcdQrToggle: false,
        hasCellularSwitch: true,
        hasTrafficClear: true,
        hasDeviceBlock: macDoc != null,
        hasDeviceRename: false,
        hasReboot: true,
        hasPowerOff: hasBat,
        hasAdminPassword: false,
        hasSms: true,
        hasSmsSend: true,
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
    final keyTag = password.isNotEmpty
        ? '<WifiWpaPreSharedKey>${const HtmlEscape().convert(password)}</WifiWpaPreSharedKey>'
        : '';
    return _apiPost(
      '/api/wlan/basic-settings',
      '<request>'
      '<WifiSsid>${const HtmlEscape().convert(ssid)}</WifiSsid>'
      '<WifiHide>${hideSsid ? 1 : 0}</WifiHide>'
      '$keyTag'
      '</request>',
    );
  }

  @override
  Future<bool> setBandConfig({
    required bool manualMode,
    required String networkMode,
    required List<String> bands,
  }) async {
    String netModeCode = '00';
    if (networkMode == '4g_only') netModeCode = '03';
    if (networkMode == '3g_only') netModeCode = '02';

    String lteBandHex = '7FFFFFFFFFFFFFFF';
    if (manualMode && bands.isNotEmpty) {
      BigInt mask = BigInt.zero;
      for (final b in bands) {
        final n = int.tryParse(b.toUpperCase().replaceAll('B', '').trim());
        if (n != null && n >= 1 && n <= 64) {
          mask |= (BigInt.one << (n - 1));
        }
      }
      if (mask > BigInt.zero) {
        lteBandHex = mask.toRadixString(16).toUpperCase();
      }
    }
    return _apiPost(
      '/api/net/net-mode',
      '<request>'
      '<NetworkMode>$netModeCode</NetworkMode>'
      '<NetworkBand>3FFFFFFF</NetworkBand>'
      '<LTEBand>$lteBandHex</LTEBand>'
      '</request>',
    );
  }

  Future<bool> _updateHiLinkMacFilter(String mac, bool block) async {
    final norm = mac.trim().toUpperCase();
    final currentDoc = await _apiGet('/api/wlan/mac-filter');
    final list = _parseBlockedMacs(currentDoc);
    if (block) {
      if (!list.contains(norm)) {
        if (list.length >= 10) return false;
        list.add(norm);
      }
    } else {
      list.removeWhere((m) => m == norm);
    }
    final sb = StringBuffer('<request><WifiMacFilterStatus>2</WifiMacFilterStatus>');
    for (int i = 0; i < 10; i++) {
      final val = i < list.length ? list[i] : '';
      sb.write('<WifiMacFilterMac$i>$val</WifiMacFilterMac$i>');
    }
    sb.write('</request>');
    final ok = await _apiPost('/api/wlan/mac-filter', sb.toString());
    if (!ok) return false;
    await Future.delayed(const Duration(seconds: 2));
    final verifyDoc = await _apiGet('/api/wlan/mac-filter');
    final verifiedList = _parseBlockedMacs(verifyDoc);
    return block ? verifiedList.contains(norm) : !verifiedList.contains(norm);
  }

  @override
  Future<bool> blockMacAddress(String macAddress) =>
      _updateHiLinkMacFilter(macAddress, true);

  @override
  Future<bool> unblockMacAddress(String macAddress) =>
      _updateHiLinkMacFilter(macAddress, false);

  @override
  Future<bool> setDeviceBlock({
    required ConnectedDevice device,
    required bool block,
  }) {
    if (device.isCurrentDevice && block) return Future.value(false);
    return _updateHiLinkMacFilter(device.macAddress, block);
  }

  @override
  Future<bool> setSpeedLimit({
    required bool enabled,
    required int downloadMbps,
    required int uploadMbps,
  }) async =>
      false;

  @override
  Future<bool> renameDevice({
    required ConnectedDevice device,
    required String newName,
  }) async =>
      false;

  @override
  Future<bool> setLcdQrCode(bool visibleOnModemScreen) async => false;

  @override
  Future<bool> changeAdminPassword(String newPassword) async => false;

  @override
  Future<bool> rebootModem() async =>
      _apiPost('/api/device/control', '<request><Control>1</Control></request>');

  @override
  Future<bool> powerOffModem() async =>
      _apiPost('/api/device/control', '<request><Control>4</Control></request>');

  @override
  Future<List<SmsMessage>> fetchSmsInbox() async {
    try {
      final raw = await _apiPostRaw(
        '/api/sms/sms-list',
        '<request>'
        '<PageIndex>1</PageIndex>'
        '<ReadCount>20</ReadCount>'
        '<BoxType>1</BoxType>'
        '<SortType>0</SortType>'
        '<Ascending>0</Ascending>'
        '<UnreadPreferred>0</UnreadPreferred>'
        '</request>',
      );
      if (raw.isEmpty || raw.contains('<error>')) return [];
      final doc = XmlDocument.parse(raw);
      final list = <SmsMessage>[];
      int i = 0;
      for (final msg in doc.rootElement.findAllElements('Message')) {
        String tag(String n) {
          final els = msg.findElements(n);
          return els.isEmpty ? '' : els.first.innerText.trim();
        }

        list.add(
          SmsMessage(
            id: tag('Index').isEmpty ? '${i++}' : tag('Index'),
            sender: tag('Phone').isEmpty ? 'غير معروف' : tag('Phone'),
            content: tag('Content'),
            timestamp: tag('Date'),
            isUnread: tag('Smstat') == '0',
          ),
        );
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<bool> toggleMobileData(bool enable) async {
    return _apiPost(
      '/api/dialup/mobile-dataswitch',
      '<request><dataswitch>${enable ? 1 : 0}</dataswitch></request>',
    );
  }

  @override
  Future<bool> clearTrafficStats() async {
    return _apiPost(
      '/api/monitoring/clear-traffic',
      '<request><ClearTraffic>1</ClearTraffic></request>',
    );
  }

  @override
  Future<bool> sendSms({
    required String phoneNumber,
    required String message,
  }) async {
    final now = DateTime.now();
    final dt =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final escPhone = const HtmlEscape().convert(phoneNumber);
    final escMsg = const HtmlEscape().convert(message);
    return _apiPost(
      '/api/sms/send-sms',
      '<request>'
      '<Index>-1</Index>'
      '<Phones><Phone>$escPhone</Phone></Phones>'
      '<Sca></Sca>'
      '<Content>$escMsg</Content>'
      '<Length>${message.length}</Length>'
      '<Reserved>1</Reserved>'
      '<Date>$dt</Date>'
      '</request>',
    );
  }

  @override
  Future<bool> deleteSms(String id) async {
    return _apiPost(
      '/api/sms/delete-sms',
      '<request><Index>${const HtmlEscape().convert(id)}</Index></request>',
    );
  }

  @override
  Future<(bool, String)> checkFirmwareUpdate() async {
    await _apiPost('/api/online-update/check-new-version', '<request></request>');
    final doc = await _apiGet('/api/online-update/status');
    final st = _findTag(doc, 'CurrentComponentStatus');
    final ver = _findTag(doc, 'Version');
    if (ver.isNotEmpty && st != '10') {
      return (true, 'يتوفر تحديث جديد لنظام هواوي ($ver) جاهز للتنزيل.');
    }
    return (true, 'تم فحص خادم التحديثات: نظام المودم محدث لآخر إصدار متاح.');
  }

  @override
  Future<(bool, String)> forceArabicLocale({
    String signature = 'تطوير زيد الريمي',
  }) async {
    final ok1 = await _apiPost(
      '/api/language/current-language',
      '<request><CurrentLanguage>ar-sa</CurrentLanguage></request>',
    );
    final ok2 = ok1 ||
        await _apiPost(
          '/api/language/current-language',
          '<request><CurrentLanguage>ar</CurrentLanguage></request>',
        );
    if (ok1 || ok2) {
      return (
        true,
        'تم تحويل لغة واجهة مودم هواوي الأصلية إلى العربية بنجاح!'
      );
    }
    return (
      false,
      'استخدم زر (واجهة المودم المعربة • $signature) لفتح صفحة المودم بالعربية الكاملة.'
    );
  }
}
