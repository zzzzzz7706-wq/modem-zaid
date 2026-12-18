import '../../models/modem_models.dart';

abstract class ModemAdapter {
  String get gatewayIp;
  String get localClientIp;
  ModemFamily get family;
  String get protocolName;

  Future<LoginOutcome> loginWithOutcome(String username, String password);
  Future<void> logout();

  Future<ModemStatus> fetchStatus({bool forceFullRefresh = false});

  Future<bool> updateWifi({
    required String ssid,
    required String password,
    required bool hideSsid,
    required int maxClients,
  });

  Future<bool> setBandConfig({
    required bool manualMode,
    required String networkMode, // 'auto', '4g_only', '3g_only'
    required List<String> bands, // ['B28', 'B3']
  });

  Future<bool> setSpeedLimit({
    required bool enabled,
    required int downloadMbps,
    required int uploadMbps,
  });

  Future<bool> setDeviceBlock({
    required ConnectedDevice device,
    required bool block,
  });

  Future<bool> blockMacAddress(String macAddress);

  Future<bool> unblockMacAddress(String macAddress);

  Future<bool> renameDevice({
    required ConnectedDevice device,
    required String newName,
  });

  Future<bool> setLcdQrCode(bool visibleOnModemScreen);

  Future<bool> changeAdminPassword(String newPassword);

  Future<bool> rebootModem();

  Future<bool> powerOffModem();

  Future<List<SmsMessage>> fetchSmsInbox();

  Future<bool> toggleMobileData(bool enable) async => false;

  Future<bool> setApnConfig({
    required String apn,
    String username = '',
    String password = '',
  }) async =>
      false;

  Future<bool> clearTrafficStats() async => false;

  Future<bool> updateWifi5g({
    required String ssid,
    required String password,
    required bool hideSsid,
    required int maxClients,
    bool enabled = true,
  }) async =>
      false;

  Future<bool> sendSms({
    required String phoneNumber,
    required String message,
  }) async =>
      false;

  Future<bool> deleteSms(String id) async => false;

  /// Sends hardware-specific developer unlock commands (ADB / Telnet / Debug USB/TCP)
  /// when supported by the connected modem chipset.
  Future<(bool, String)> unlockDeveloperMode() async =>
      (false, 'هذا الطراز لا يدعم فتح وضع ADB/Telnet عبر أوامر الواي فاي المباشرة.');

  /// Queries or triggers the modem's built-in OTA firmware update check.
  Future<(bool, String)> checkFirmwareUpdate() async =>
      (false, 'لا يتوفر خادم تحديث هوائي (OTA) مستجيب لهذا الطراز حالياً.');

  /// Forces hidden Arabic WebUI locale (`ar`) in the modem's NVRAM (erased on factory reset)
  /// when supported by the firmware.
  Future<(bool, String)> forceArabicLocale({
    String signature = 'تطوير زيد الريمي',
  }) async =>
      (false, 'هذا الطراز لا يحتوي على حزمة لغة عربية مخفية في ذاكرة الإعدادات — استخدم (واجهة المودم المعربة) لفتحها بالعربية فوراً.');

  /// Updates the text lines shown on the modem's physical LCD screen
  /// (primary line, optional secondary 5GHz/dual line, and optional Wi-Fi Key line).
  Future<(bool, String)> updateModemScreenDisplay({
    required String primaryText,
    String? secondaryText,
    String? passwordText,
    required ModemStatus currentStatus,
  }) async {
    final newPass = (passwordText != null && passwordText.trim().length >= 8)
        ? passwordText.trim()
        : currentStatus.wifiPassword;
    final ok1 = await updateWifi(
      ssid: primaryText.trim(),
      password: newPass,
      hideSsid: currentStatus.isHiddenSsid,
      maxClients: currentStatus.maxClients > 0 ? currentStatus.maxClients : 10,
    );
    bool ok2 = false;
    final sec = (secondaryText ?? '').trim();
    if (sec.isNotEmpty && currentStatus.capabilities.hasDualBandWifi) {
      ok2 = await updateWifi5g(
        ssid: sec,
        password: currentStatus.wifi5gPassword.isNotEmpty
            ? currentStatus.wifi5gPassword
            : newPass,
        hideSsid: currentStatus.isHidden5gSsid,
        maxClients:
            currentStatus.maxClients5g > 0 ? currentStatus.maxClients5g : 10,
        enabled: true,
      );
    }
    if (ok1 || ok2) {
      return (
        true,
        sec.isNotEmpty && ok2
            ? 'تم تحديث السطر الأول ($primaryText) والسطر الثاني ($sec) على شاشة المودم بنجاح!'
            : 'تم تحديث النص الظاهر على شاشة المودم ($primaryText) بنجاح!'
      );
    }
    return (false, 'تعذر تحديث بيانات شاشة المودم في هذا الطراز.');
  }
}
