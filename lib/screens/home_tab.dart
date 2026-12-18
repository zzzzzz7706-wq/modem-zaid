import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/modem_models.dart';
import '../services/app_controller.dart';
import '../widgets/balance_inquiry_sheet.dart';
import '../widgets/gauges_and_cards.dart';
import '../widgets/wifi_quick_modal.dart';

class HomeTab extends StatelessWidget {
  final AppController controller;
  final VoidCallback onJumpToDevices;
  final VoidCallback onOpenSms;

  const HomeTab({
    super.key,
    required this.controller,
    required this.onJumpToDevices,
    required this.onOpenSms,
  });

  Widget _buildModemHeroBanner(BuildContext context, ModemStatus s, dynamic p) {
    // Live number of THIS modem only – never a number from a previous modem.
    final modemNum = s.modemPhoneNumber;
    final modelLabel = controller.identity.modelName.isNotEmpty
        ? controller.identity.modelName
        : s.deviceModel;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            p.accentPrimary.withOpacity(0.18),
            p.bgCard,
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.accentPrimary.withOpacity(0.42)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.accentPrimary.withOpacity(0.18),
              border: Border.all(color: p.accentPrimary.withOpacity(0.45)),
            ),
            child: Icon(
              Icons.sim_card_rounded,
              color: p.accentPrimary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    if (modelLabel.isNotEmpty) modelLabel,
                    if (controller.displayOperatorName.isNotEmpty)
                      controller.displayOperatorName,
                    controller.isConnectionLost ? 'إعادة اتصال...' : 'مباشر',
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: controller.isConnectionLost
                        ? p.warning
                        : p.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      modemNum.isNotEmpty ? 'رقم المودم: ' : 'البوابة: ',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        modemNum.isNotEmpty
                            ? modemNum
                            : (s.lanIp.isNotEmpty
                                ? s.lanIp
                                : controller.identity.gatewayIp),
                        textDirection: TextDirection.ltr,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: modemNum.isNotEmpty
                              ? p.accentSecondary
                              : p.textSecondary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (modemNum.isNotEmpty)
            IconButton(
              tooltip: 'نسخ رقم المودم',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: modemNum));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('تم نسخ رقم المودم ($modemNum)')),
                );
              },
              icon: Icon(Icons.copy_rounded, size: 19, color: p.textPrimary),
            ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showBalanceInquirySheet(context, controller),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: p.accentPrimary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'الرصيد',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _isShortcutSupported(String id, ModemStatus s) {
    final cap = s.capabilities;
    switch (id) {
      case 'wifi':
        return cap.hasWifiEdit;
      case 'branded_webui':
        return true;
      case 'mobile_data':
        return cap.hasCellularSwitch;
      case 'reboot':
        return cap.hasReboot;
      case 'speed':
        return cap.hasSpeedLimit;
      case 'apn':
        return cap.hasApnSettings;
      case 'clear_traffic':
        return cap.hasTrafficClear;
      case 'admin_pass':
        return cap.hasAdminPassword;
      case 'devices':
        return cap.hasConnectedDevices || cap.hasDeviceBlock;
      case 'power_off':
        return cap.hasPowerOff;
      case 'band_lock':
        return cap.hasBandLock;
      case 'wifi_qr':
        return s.ssid.isNotEmpty;
      case 'sms':
        return cap.hasSms;
      default:
        return false;
    }
  }

  Widget _buildCellularDataBanner(
      BuildContext context, ModemStatus s, dynamic p) {
    final connected = s.wanConnected;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: connected
              ? p.success.withOpacity(0.45)
              : p.borderSubtle.withOpacity(0.75),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (connected ? p.success : p.textSecondary).withOpacity(0.14),
            ),
            child: Icon(
              connected
                  ? Icons.swap_vert_circle_rounded
                  : Icons.portable_wifi_off_rounded,
              color: connected ? p.success : p.textSecondary,
              size: 22,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  connected ? 'اتصال بيانات الإنترنت: متصل' : 'بيانات الإنترنت: متوقف',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                Text(
                  [
                    if (s.networkType.isNotEmpty) s.networkType,
                    if (s.band.isNotEmpty) s.band,
                    if (s.rxRateBps > 0 || s.txRateBps > 0)
                      '↓ ${ModemStatus.formatSpeed(s.rxRateBps)}  ↑ ${ModemStatus.formatSpeed(s.txRateBps)}'
                    else if (s.apnName.isNotEmpty)
                      'APN: ${s.apnName}',
                  ].join(' • '),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: p.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: connected,
            activeColor: p.success,
            onChanged: controller.isBusyAction
                ? null
                : (val) => controller.toggleMobileData(val),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = controller.palette;
    final s = controller.status;
    final cap = s.capabilities;
    final enabledShortcuts = controller.shortcuts
        .where((item) => item.enabled && _isShortcutSupported(item.id, s))
        .toList();

    final metricCards = <Widget>[
      if (cap.hasBattery) _buildBatteryCard(context, s, p),
      if (cap.hasDataUsage) _buildDataUsageCard(context, s, p),
      if (cap.hasSignalMetrics) _buildSignalCard(context, s, p),
      if (cap.hasConnectedDevices) _buildConnectedDevicesCard(context, s, p),
    ];

    final cardRows = <Widget>[];
    for (var i = 0; i < metricCards.length; i += 2) {
      if (i + 1 < metricCards.length) {
        cardRows.add(
          Row(
            children: [
              Expanded(child: metricCards[i]),
              const SizedBox(width: 12),
              Expanded(child: metricCards[i + 1]),
            ],
          ),
        );
      } else {
        cardRows.add(metricCards[i]);
      }
      cardRows.add(const SizedBox(height: 12));
    }

    return RefreshIndicator(
      color: p.accentPrimary,
      backgroundColor: p.bgCard,
      onRefresh: () => controller.refreshStatus(full: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 105),
        children: [
          // Hero Banner: اسم المودم + فحص الرصيد (ورقم المودم إن توفر فعلياً)
          _buildModemHeroBanner(context, s, p),

          // Live Cellular Connection Switch (اتصال الشبكة ON/OFF)
          if (cap.hasCellularSwitch) _buildCellularDataBanner(context, s, p),

          // Adaptive Real Metric Cards (only supported sections appear)
          ...cardRows,

          // Shortcuts Container Card (only genuinely supported shortcuts appear)
          if (enabledShortcuts.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.bgCard,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: p.bgElevated,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.grid_view_rounded,
                              size: 18,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'الاختصارات المدعومة',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => _showEditShortcutsSheet(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: p.bgElevated,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: p.borderSubtle),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'تعديل الاختصارات',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: p.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Icon(
                                Icons.edit_outlined,
                                size: 14,
                                color: p.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: enabledShortcuts.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.94,
                    ),
                    itemBuilder: (ctx, index) {
                      final item = enabledShortcuts[index];
                      return _buildShortcutTile(context, item, p);
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBatteryCard(BuildContext context, ModemStatus s, dynamic p) {
    final String badgeText = !s.hasBattery
        ? 'كهرباء مباشرة'
        : (s.isCharging ? 'جاري الشحن ⚡' : 'لا يشحن');
    final Color badgeColor = !s.hasBattery
        ? p.info
        : (s.isCharging
            ? p.success
            : (s.batteryPercent <= 20 ? p.danger : p.textSecondary));

    return Container(
      height: 196,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'البطارية',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              Icon(
                s.isCharging
                    ? Icons.battery_charging_full_rounded
                    : Icons.battery_4_bar_rounded,
                size: 18,
                color: p.warning,
              ),
            ],
          ),
          BatteryRingGauge(
            percent: s.batteryPercent,
            hasBattery: s.hasBattery,
            isCharging: s.isCharging,
            palette: p,
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor.withOpacity(0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: badgeColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataUsageCard(BuildContext context, ModemStatus s, dynamic p) {
    return Container(
      height: 196,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'استهلاك البيانات',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              InkWell(
                onTap: () => controller.refreshStatus(full: true),
                child: Icon(Icons.refresh_rounded, size: 18, color: p.warning),
              ),
            ],
          ),
          DataUsageRingGauge(
            rxBytes: s.rxBytes,
            txBytes: s.txBytes,
            centerText: ModemStatus.formatBytesCompact(s.totalBytes),
            palette: p,
          ),
          Column(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      ModemStatus.formatBytesCompact(s.txBytes),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    Icon(Icons.arrow_upward_rounded, size: 12, color: p.warning),
                    const SizedBox(width: 8),
                    Text(
                      ModemStatus.formatBytesCompact(s.rxBytes),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    Icon(Icons.arrow_downward_rounded, size: 12, color: p.info),
                  ],
                ),
              ),
              if (s.capabilities.hasUptime) ...[
                const SizedBox(height: 2),
                Text(
                  s.formattedUptimeClock,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: p.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSignalCard(BuildContext context, ModemStatus s, dynamic p) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: s.capabilities.hasBandLock
          ? () => showBandLockModal(context, controller)
          : null,
      child: Container(
        height: 172,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.bgCard,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'قوة الإشارة',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                Icon(Icons.sensors_rounded, size: 18, color: p.success),
              ],
            ),
            SignalGaugeAndBars(
              signalPercent: s.signalPercent,
              signalBars: s.signalBars,
              palette: p,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: p.success.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    s.signalQualityArabic,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: p.success,
                    ),
                  ),
                ),
                if (s.band.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: p.accentPrimary.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      s.band,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: p.accentPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectedDevicesCard(
      BuildContext context, ModemStatus s, dynamic p) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onJumpToDevices,
      child: Container(
        height: 172,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.bgCard,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
        ),
        child: Stack(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الأجهزة المتصلة',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                Icon(Icons.devices_rounded, size: 18, color: p.info),
              ],
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  '${s.connectedDevicesCount}',
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ),
            if (s.capabilities.hasMaxClients && s.maxClients > 0)
              Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.info.withOpacity(0.14),
                    border: Border.all(color: p.info.withOpacity(0.45)),
                  ),
                  child: Text(
                    '${s.maxClients}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: p.info,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildShortcutTile(
    BuildContext context,
    ShortcutItemConfig item,
    dynamic p,
  ) {
    late final IconData icon;
    late final Color color;
    late final VoidCallback onTap;

    switch (item.id) {
      case 'wifi':
        icon = Icons.wifi_rounded;
        color = p.info;
        onTap = () => showWifiQuickModal(context, controller);
        break;
      case 'branded_webui':
        icon = Icons.language_rounded;
        color = const Color(0xFF10B981);
        onTap = () => controller.openBrandedModemWebUi();
        break;
      case 'mobile_data':
        final conn = controller.status.wanConnected;
        icon = conn
            ? Icons.swap_vert_circle_rounded
            : Icons.portable_wifi_off_rounded;
        color = conn ? p.success : p.textSecondary;
        onTap = () => controller.toggleMobileData(!conn);
        break;
      case 'reboot':
        icon = Icons.restart_alt_rounded;
        color = p.warning;
        onTap = () => _confirmRebootOrPower(context, isReboot: true);
        break;
      case 'speed':
        icon = Icons.speed_rounded;
        color = p.success;
        onTap = () => showSpeedLimitModal(context, controller);
        break;
      case 'apn':
        icon = Icons.hub_outlined;
        color = const Color(0xFF06B6D4);
        onTap = () => showApnConfigModal(context, controller);
        break;
      case 'clear_traffic':
        icon = Icons.cleaning_services_rounded;
        color = const Color(0xFFA855F7);
        onTap = () async {
          final ok = await controller.clearTrafficCounter();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  ok
                      ? 'تم تصفير عداد إحصائيات البيانات في المودم'
                      : 'تعذر تصفير عداد البيانات',
                ),
              ),
            );
          }
        };
        break;
      case 'admin_pass':
        icon = Icons.lock_person_rounded;
        color = p.accentPrimary;
        onTap = () => showAdminPasswordModal(context, controller);
        break;
      case 'devices':
        icon = Icons.shield_outlined;
        color = p.danger;
        onTap = onJumpToDevices;
        break;
      case 'power_off':
        icon = Icons.power_settings_new_rounded;
        color = const Color(0xFF38BDF8);
        onTap = () => _confirmRebootOrPower(context, isReboot: false);
        break;
      case 'band_lock':
        icon = Icons.cell_tower_rounded;
        color = p.accentSecondary;
        onTap = () => showBandLockModal(context, controller);
        break;
      case 'wifi_qr':
        icon = Icons.qr_code_2_rounded;
        color = const Color(0xFF14B8A6);
        onTap = () => showWifiQrSheet(context, controller);
        break;
      default:
        icon = Icons.sms_outlined;
        color = const Color(0xFFF59E0B);
        onTap = onOpenSms;
        break;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: p.bgElevated.withOpacity(0.55),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.borderSubtle.withOpacity(0.6)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withOpacity(0.15),
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(height: 8),
            Text(
              item.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRebootOrPower(
    BuildContext context, {
    required bool isReboot,
  }) async {
    final p = controller.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isReboot ? 'إعادة تشغيل المودم' : 'إيقاف تشغيل المودم',
          style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Text(
          isReboot
              ? 'هل تريد إعادة تشغيل المودم الآن؟ سينقطع اتصال الواي فاي لمدة 30 ثانية تقريباً.'
              : 'هل أنت متأكد من إيقاف تشغيل المودم بالكامل عن بُعد؟',
          style: TextStyle(color: p.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isReboot ? p.warning : p.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isReboot ? 'إعادة التشغيل' : 'إيقاف التشغيل'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final ok = isReboot
          ? await controller.rebootModem()
          : await controller.powerOffModem();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? (isReboot
                      ? 'تم إرسال أمر إعادة تشغيل المودم بنجاح'
                      : 'تم إرسال أمر إيقاف تشغيل المودم بنجاح')
                  : 'تعذر تنفيذ الأمر على هذا المودم',
            ),
          ),
        );
      }
    }
  }

  void _showEditShortcutsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: controller.palette.bgCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return ListenableBuilder(
          listenable: controller,
          builder: (ctx, _) {
            final p = controller.palette;
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'تخصيص الاختصارات السريعة',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: controller.shortcuts
                          .where(
                            (sc) => _isShortcutSupported(
                              sc.id,
                              controller.status,
                            ),
                          )
                          .map(
                            (sc) => SwitchListTile(
                              title: Text(
                                sc.title,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              value: sc.enabled,
                              activeColor: p.accentPrimary,
                              onChanged: (_) => controller.toggleShortcut(sc.id),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
