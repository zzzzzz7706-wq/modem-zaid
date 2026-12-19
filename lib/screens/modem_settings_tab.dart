import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/modem_models.dart';
import '../services/app_controller.dart';
import '../widgets/devices_manager_sheet.dart';
import '../widgets/wifi_quick_modal.dart';

class ModemSettingsTab extends StatefulWidget {
  final AppController controller;
  final int initialSubTab;

  const ModemSettingsTab({
    super.key,
    required this.controller,
    this.initialSubTab = 0,
  });

  @override
  State<ModemSettingsTab> createState() => _ModemSettingsTabState();
}

class _ModemSettingsTabState extends State<ModemSettingsTab> {
  late int _subTabIndex;
  bool _deviceInfoExpanded = false;
  bool _showWifiPassword = false;
  bool _showAdminPassword = false;

  @override
  void initState() {
    super.initState();
    _subTabIndex = widget.initialSubTab;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.controller.palette;
    final s = widget.controller.status;
    final cap = s.capabilities;

    final hasNetworkTab = s.ssid.isNotEmpty ||
        cap.hasWifiEdit ||
        cap.hasBandLock ||
        cap.hasCellularSwitch ||
        cap.hasApnSettings;
    final hasControlTab = cap.hasSpeedLimit;
    const hasGeneralTab = true;

    final availableTabs = <(int id, IconData icon, String title)>[
      (0, Icons.info_outline_rounded, 'نظرة سريعة'),
      if (hasNetworkTab) (1, Icons.wifi_rounded, 'إعدادات الشبكة'),
      if (hasControlTab) (2, Icons.speed_rounded, 'التحكم'),
      if (hasGeneralTab) (3, Icons.settings_outlined, 'إعدادات عامة'),
    ];

    final activeTabId = availableTabs.any((t) => t.$1 == _subTabIndex)
        ? _subTabIndex
        : availableTabs.first.$1;

    return Column(
      children: [
        if (availableTabs.length > 1)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            decoration: BoxDecoration(
              color: p.bgCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
            ),
            child: Row(
              children: [
                for (final t in availableTabs)
                  _subTabButton(t.$1, activeTabId == t.$1, t.$2, t.$3, p),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            color: p.accentPrimary,
            backgroundColor: p.bgCard,
            onRefresh: () => widget.controller.refreshStatus(full: true),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
              children: [
                if (activeTabId == 0) ..._buildQuickOverview(context, s, p),
                if (activeTabId == 1) ..._buildNetworkSettings(context, s, p),
                if (activeTabId == 2) ..._buildControlSettings(context, s, p),
                if (activeTabId == 3) ..._buildGeneralSettings(context, s, p),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _subTabButton(
      int index, bool active, IconData icon, String title, dynamic p) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _subTabIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          decoration: BoxDecoration(
            border: active
                ? Border(
                    bottom: BorderSide(color: p.accentSecondary, width: 2.5),
                  )
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: active ? p.accentSecondary : p.textSecondary,
              ),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? p.accentSecondary : p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static bool _hasRealVal(String v) {
    final t = v.trim();
    return t.isNotEmpty &&
        t != '-' &&
        t != 'غير متاح' &&
        t != '0.0.0.0' &&
        t.toLowerCase() != 'null' &&
        t.toLowerCase() != 'na';
  }

  // --- Sub-Tab 0: نظرة سريعة ---
  List<Widget> _buildQuickOverview(
      BuildContext context, ModemStatus s, dynamic p) {
    final cap = s.capabilities;
    final modelVal = widget.controller.identity.modelName.isNotEmpty
        ? widget.controller.identity.modelName
        : s.deviceModel;

    return [
      // 1. Expandable معلومات الجهاز (يعرض الحقول الحقيقية المتوفرة فقط)
      Container(
        decoration: BoxDecoration(
          color: p.bgCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () =>
                  setState(() => _deviceInfoExpanded = !_deviceInfoExpanded),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        _iconBox(Icons.smartphone_rounded, p.accentSecondary, p),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'معلومات الجهاز والحالة',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                            if (s.modemPhoneNumber.isNotEmpty)
                              Text(
                                'رقم المودم: ${s.modemPhoneNumber}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: p.accentSecondary,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    Icon(
                      _deviceInfoExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: p.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
            if (_deviceInfoExpanded) ...[
              Divider(height: 1, color: p.borderSubtle),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (s.modemPhoneNumber.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'رقم خدمة يمن فورجي',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.textSecondary,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  s.modemPhoneNumber,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: p.accentSecondary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(
                                        text: s.modemPhoneNumber));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            'تم نسخ رقم الخدمة (${s.modemPhoneNumber})'),
                                      ),
                                    );
                                  },
                                  child: Icon(Icons.copy_rounded,
                                      size: 16, color: p.accentSecondary),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (_hasRealVal(modelVal))
                      _detailRow('طراز المودم', modelVal, p),
                    if (_hasRealVal(widget.controller.identity.vendor))
                      _detailRow(
                          'الشركة المصنعة', widget.controller.identity.vendor, p),
                    if (_hasRealVal(widget.controller.displayOperatorName))
                      _detailRow('مزود الخدمة',
                          widget.controller.displayOperatorName, p),
                    if (_hasRealVal(s.band))
                      _detailRow('نطاق التردد الحالي', s.band, p),
                    if (_hasRealVal(s.rsrp))
                      _detailRow('قوة الإشارة (dBm)', s.rsrp, p),
                    if (_hasRealVal(s.apnName))
                      _detailRow('نقطة الوصول (APN)', s.apnName, p),
                    if (_hasRealVal(s.lanIp))
                      _detailRow('عنوان المودم (LAN)', s.lanIp, p),
                    if (_hasRealVal(s.wanIp))
                      _detailRow('عنوان الشبكة (WAN IP)', s.wanIp, p),
                    if (_hasRealVal(s.macAddress))
                      _detailRow('عنوان MAC للمودم', s.macAddress, p),
                    if (_hasRealVal(s.imei))
                      _detailRow('الرقم التسلسلي للمودم (IMEI)', s.imei, p),
                    if (_hasRealVal(s.iccid))
                      _detailRow('الرقم التسلسلي للشريحة (ICCID)', s.iccid, p),
                    if (_hasRealVal(s.imsi))
                      _detailRow('معرف المشترك الدولي (IMSI)', s.imsi, p),
                    if (_hasRealVal(s.softwareVersion))
                      _detailRow('إصدار النظام', s.softwareVersion, p),
                    if (_hasRealVal(s.hardwareVersion))
                      _detailRow('إصدار العتاد', s.hardwareVersion, p),
                    ...s.translatedExtras.entries
                        .where((e) => _hasRealVal(e.value))
                        .map((e) => _detailRow(e.key, e.value, p)),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),

      // 2. إحصائيات البيانات + زر تصفير العداد
      if (cap.hasDataUsage) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      _iconBox(
                          Icons.pie_chart_outline_rounded, p.accentSecondary, p),
                      const SizedBox(width: 10),
                      Text(
                        'إحصائيات البيانات',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (cap.hasTrafficClear)
                    _editActionPill(
                      label: 'تصفير العداد',
                      icon: Icons.cleaning_services_rounded,
                      p: p,
                      onTap: () async {
                        final ok =
                            await widget.controller.clearTrafficCounter();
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
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _statMiniCard(
                      icon: Icons.arrow_downward_rounded,
                      color: p.success,
                      value: ModemStatus.formatBytesArabicDetailed(s.rxBytes),
                      label: 'تم تنزيله (الجلسة)',
                      sub: s.rxRateBps > 0
                          ? ModemStatus.formatSpeed(s.rxRateBps)
                          : '',
                      p: p,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _statMiniCard(
                      icon: Icons.arrow_upward_rounded,
                      color: p.danger,
                      value: ModemStatus.formatBytesArabicDetailed(s.txBytes),
                      label: 'تم رفعه (الجلسة)',
                      sub: s.txRateBps > 0
                          ? ModemStatus.formatSpeed(s.txRateBps)
                          : '',
                      p: p,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _statMiniCard(
                      icon: Icons.sync_rounded,
                      color: p.info,
                      value: ModemStatus.formatBytesArabicDetailed(
                        s.monthlyTotalBytes > 0
                            ? s.monthlyTotalBytes
                            : s.totalBytes,
                      ),
                      label: s.monthlyTotalBytes > 0
                          ? 'إجمالي الشهر التراكمي'
                          : 'إجمالي الجلسة',
                      sub: '',
                      p: p,
                    ),
                  ),
                  if (cap.hasUptime) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statMiniCard(
                        icon: Icons.access_time_rounded,
                        color: p.warning,
                        value: s.formattedSessionHours,
                        label: 'وقت التشغيل',
                        sub: s.formattedUptimeClock,
                        p: p,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],

      // 3. إدارة الأجهزة المتصلة والسابقة والمحظورة
      if (cap.hasConnectedDevices || cap.hasDeviceBlock) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
          ),
          child: DevicesManagerPanel(
            controller: widget.controller,
          ),
        ),
      ],
    ];
  }

  // --- Sub-Tab 1: إعدادات الشبكة ---
  List<Widget> _buildNetworkSettings(
      BuildContext context, ModemStatus s, dynamic p) {
    final cap = s.capabilities;
    return [
      // Card 0: اتصال الشبكة الخلوية (ON / OFF)
      if (cap.hasCellularSwitch) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
          ),
          child: Row(
            children: [
              _iconBox(
                Icons.swap_vert_circle_rounded,
                s.wanConnected ? p.success : p.textSecondary,
                p,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'اتصال بيانات الشبكة (4G WAN)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      s.wanConnected
                          ? 'متصل بالإنترنت ${s.wanIp != "-" ? "• ${s.wanIp}" : ""}'
                          : 'مفصول حالياً عن برج البيانات',
                      style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: s.wanConnected,
                activeColor: p.success,
                onChanged: widget.controller.isBusyAction
                    ? null
                    : (val) => widget.controller.toggleMobileData(val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],

      if (s.ssid.isNotEmpty || cap.hasWifiEdit) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      _iconBox(Icons.wifi_rounded, p.accentSecondary, p),
                      const SizedBox(width: 10),
                      Text(
                        cap.hasDualBandWifi
                            ? 'شبكات الواي فاي (2.4G / 5G)'
                            : 'معلومات الواي فاي',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (cap.hasWifiEdit)
                    _editActionPill(
                      label: 'إعداد',
                      icon: Icons.edit_rounded,
                      p: p,
                      onTap: () =>
                          showWifiQuickModal(context, widget.controller),
                    ),
                ],
              ),
              if (s.ssid.isNotEmpty) ...[
                const SizedBox(height: 16),
                _wifiInfoField(
                  title: cap.hasDualBandWifi
                      ? 'اسم شبكة 2.4GHz (SSID)'
                      : 'اسم الشبكة (SSID)',
                  value: s.ssid,
                  trailing: IconButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: s.ssid));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ اسم الشبكة')),
                      );
                    },
                    icon: Icon(Icons.copy_rounded,
                        size: 18, color: p.textSecondary),
                  ),
                  p: p,
                ),
              ],
              if (cap.hasDualBandWifi && s.ssid5g.isNotEmpty) ...[
                const SizedBox(height: 10),
                _wifiInfoField(
                  title: 'اسم شبكة 5GHz / 5.8GHz (SSID)',
                  value: s.ssid5g,
                  trailing: TextButton(
                    onPressed: () => showWifiQuickModal(
                      context,
                      widget.controller,
                      initial5g: true,
                    ),
                    child: Text(
                      'تعديل 5G',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: p.accentSecondary,
                      ),
                    ),
                  ),
                  p: p,
                ),
              ],
              if (cap.hasHideSsid || s.securityMode.isNotEmpty) ...[
                const SizedBox(height: 10),
                _wifiInfoField(
                  title: 'الحماية والظهور',
                  value: [
                    s.securityMode == 'None' || s.securityMode == 'OPEN'
                        ? 'مفتوحة'
                        : 'محمية (${s.securityMode})',
                    if (cap.hasHideSsid) s.isHiddenSsid ? 'مخفية' : 'ظاهرة',
                  ].join(' • '),
                  p: p,
                ),
              ],
              if (s.wifiPassword.isNotEmpty) ...[
                const SizedBox(height: 10),
                _wifiInfoField(
                  title: 'كلمة المرور',
                  value: _showWifiPassword ? s.wifiPassword : '••••••••••',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => setState(
                            () => _showWifiPassword = !_showWifiPassword),
                        icon: Icon(
                          _showWifiPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 19,
                          color: p.accentSecondary,
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: s.wifiPassword));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ كلمة المرور')),
                          );
                        },
                        icon: Icon(Icons.copy_rounded,
                            size: 18, color: p.accentSecondary),
                      ),
                    ],
                  ),
                  p: p,
                ),
              ],
            ],
          ),
        ),
      ],

      // Card 2: إعدادات الأبراج والنطاقات
      if (cap.hasBandLock) ...[
        const SizedBox(height: 14),
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => showBandLockModal(context, widget.controller),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.bgCard,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
            ),
            child: Row(
              children: [
                _iconBox(Icons.cell_tower_rounded, p.accentPrimary, p),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'إعدادات الأبراج وتثبيت الترددات',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                      Text(
                        s.isManualBand
                            ? 'مثبت يدوياً على (${s.selectedBands.join(", ")})'
                            : 'وضع الاختيار التلقائي للأبراج مفعل',
                        style:
                            TextStyle(fontSize: 11.5, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (s.band.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: p.accentPrimary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      s.band,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.accentPrimary,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
              ],
            ),
          ),
        ),
      ],

      // Card 3: إعدادات نقطة الوصول (APN)
      if (cap.hasApnSettings) ...[
        const SizedBox(height: 14),
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => showApnConfigModal(context, widget.controller),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.bgCard,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
            ),
            child: Row(
              children: [
                _iconBox(Icons.hub_outlined, p.info, p),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'إعدادات نقطة الوصول (APN)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                      Text(
                        s.apnName.isNotEmpty
                            ? 'نقطة الوصول النشطة: ${s.apnName}'
                            : 'تعديل أو ضبط نقطة الوصول للشبكة',
                        style:
                            TextStyle(fontSize: 11.5, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                _editActionPill(
                  label: 'ضبط',
                  icon: Icons.edit_rounded,
                  p: p,
                  onTap: () => showApnConfigModal(context, widget.controller),
                ),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  // --- Sub-Tab 2: التحكم (تحديد السرعة) ---
  List<Widget> _buildControlSettings(
      BuildContext context, ModemStatus s, dynamic p) {
    if (!s.capabilities.hasSpeedLimit) return const [];
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.bgCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    _iconBox(Icons.speed_rounded, p.success, p),
                    const SizedBox(width: 10),
                    Text(
                      'إعداد حدود السرعة',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                  ],
                ),
                _editActionPill(
                  label: 'إعداد',
                  icon: Icons.edit_rounded,
                  p: p,
                  onTap: () => showSpeedLimitModal(context, widget.controller),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.bgElevated.withOpacity(0.65),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.borderSubtle),
              ),
              child: Row(
                children: [
                  Icon(
                    s.speedLimitEnabled
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    color: s.speedLimitEnabled ? p.success : p.textSecondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الحالة',
                          style:
                              TextStyle(fontSize: 11.5, color: p.textSecondary),
                        ),
                        Text(
                          s.speedLimitEnabled
                              ? 'مفعل: الحد الأقصى ${s.downloadLimitMbps} Mbps'
                              : 'تحديد السرعة غير مفعل',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }

  // --- Sub-Tab 3: إعدادات عامة (تظهر فقط البطاقات المدعومة فعلياً في المودم) ---
  List<Widget> _buildGeneralSettings(
      BuildContext context, ModemStatus s, dynamic p) {
    final cap = s.capabilities;
    return [
      if (s.dhcpStartIp.isNotEmpty && s.dhcpEndIp.isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _iconBox(Icons.router_outlined, p.info, p),
                  const SizedBox(width: 10),
                  Text(
                    'الشبكة المحلية و DHCP',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _detailRow('عنوان بوابة المودم', s.lanIp, p),
              _detailRow('بداية نطاق DHCP', s.dhcpStartIp, p),
              _detailRow('نهاية نطاق DHCP', s.dhcpEndIp, p),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
      if (cap.hasAdminPassword) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      _iconBox(Icons.admin_panel_settings_outlined,
                          p.accentSecondary, p),
                      const SizedBox(width: 10),
                      Text(
                        'إعدادات كلمة مرور المدير',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  _editActionPill(
                    label: 'إعداد',
                    icon: Icons.edit_rounded,
                    p: p,
                    onTap: () =>
                        showAdminPasswordModal(context, widget.controller),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: p.bgElevated.withOpacity(0.65),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.borderSubtle),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'كلمة مرور مدير المودم (${s.adminUsername})',
                          style:
                              TextStyle(fontSize: 11.5, color: p.textSecondary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _showAdminPassword
                              ? (s.adminPassword.isEmpty
                                  ? 'admin'
                                  : s.adminPassword)
                              : '••••••••',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () => setState(
                          () => _showAdminPassword = !_showAdminPassword),
                      icon: Icon(
                        _showAdminPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: p.accentSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],

      if (cap.hasLcdQrToggle || s.ssid.isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
          ),
          child: Column(
            children: [
              if (cap.hasLcdQrToggle) ...[
                Row(
                  children: [
                    _iconBox(Icons.qr_code_2_rounded, p.info, p),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'عرض الباركود في شاشة المودم',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            s.lcdQrEnabled ? 'مفعل على الشاشة' : 'غير مفعل',
                            style: TextStyle(
                              fontSize: 11.5,
                              color:
                                  s.lcdQrEnabled ? p.success : p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: s.lcdQrEnabled,
                      activeColor: p.info,
                      onChanged: (val) =>
                          widget.controller.toggleLcdQrCode(val),
                    ),
                  ],
                ),
                if (s.ssid.isNotEmpty) const Divider(height: 22),
              ],
              if (s.ssid.isNotEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      side: BorderSide(color: p.borderSubtle),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () =>
                        showWifiQrSheet(context, widget.controller),
                    icon: Icon(Icons.qr_code_scanner_rounded, color: p.info),
                    label: Text(
                      'عرض باركود الواي فاي على الهاتف',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],

      // Developer-Only Modem Customization & System Control Card (Protected by Admin Code)
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.bgCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.accentPrimary.withOpacity(0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    _iconBox(
                      widget.controller.isDeveloperUnlocked
                          ? Icons.verified_user_rounded
                          : Icons.lock_person_rounded,
                      p.accentPrimary,
                      p,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'لوحة المطور وتخصيص المودم',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                  ],
                ),
                _editActionPill(
                  label: widget.controller.isDeveloperUnlocked
                      ? 'فتح اللوحة'
                      : 'دخول المطور',
                  icon: widget.controller.isDeveloperUnlocked
                      ? Icons.tune_rounded
                      : Icons.key_rounded,
                  p: p,
                  onTap: () => _promptDeveloperGateAndOpen(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'قسم خاص بالمطور لتخصيص صفحة المودم، تعديل اسم المشغل (بدل YT)، التعريب الرسمي، كتابة التوقيع على الشاشة، وأدوات النظام.',
              style: TextStyle(fontSize: 12, color: p.textSecondary),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),

      if (cap.hasReboot) ...[
        _powerCard(
          context: context,
          title: 'إعادة تشغيل المودم',
          subtitle: 'أعد تشغيل المودم لتطبيق التغييرات أو حل مشاكل الاتصال.',
          buttonLabel: 'إعادة تشغيل',
          icon: Icons.restart_alt_rounded,
          color: p.danger,
          isReboot: true,
          p: p,
        ),
        const SizedBox(height: 14),
      ],

      if (cap.hasPowerOff)
        _powerCard(
          context: context,
          title: 'إيقاف تشغيل المودم',
          subtitle: 'إغلاق المودم تماماً عن بُعد للحفاظ على شحن البطارية.',
          buttonLabel: 'إيقاف التشغيل',
          icon: Icons.power_settings_new_rounded,
          color: p.warning,
          isReboot: false,
          p: p,
        ),
    ];
  }

  Future<void> _promptDeveloperGateAndOpen(BuildContext context) async {
    final c = widget.controller;
    if (c.isDeveloperUnlocked) {
      _openSystemToolsSheet(context);
      return;
    }

    final p = c.palette;
    final codeCtrl = TextEditingController();
    bool obscure = true;
    String errorMsg = '';

    final unlocked = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: p.bgCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: p.borderSubtle),
          ),
          title: Row(
            children: [
              Icon(Icons.lock_person_rounded, color: p.accentPrimary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'دخول لوحة تحكم المطور',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'أدخل رمز الأدمن الخاص بالمطور لفتح لوحة تخصيص المودم والصفحة:',
                style: TextStyle(fontSize: 12.5, color: p.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: codeCtrl,
                obscureText: obscure,
                autofocus: true,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
                onSubmitted: (val) {
                  if (c.verifyDeveloperCode(val)) {
                    Navigator.pop(ctx, true);
                  } else {
                    setDlg(() =>
                        errorMsg = 'رمز الأدمن غير صحيح — هذه اللوحة للمطور فقط');
                  }
                },
                decoration: InputDecoration(
                  labelText: 'رمز الأدمن السري',
                  filled: true,
                  fillColor: p.bgElevated,
                  suffixIcon: IconButton(
                    onPressed: () => setDlg(() => obscure = !obscure),
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: p.accentSecondary,
                      size: 19,
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              if (errorMsg.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.danger,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('إلغاء', style: TextStyle(color: p.textSecondary)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.accentPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                if (c.verifyDeveloperCode(codeCtrl.text)) {
                  Navigator.pop(ctx, true);
                } else {
                  setDlg(() =>
                      errorMsg = 'رمز الأدمن غير صحيح — هذه اللوحة للمطور فقط');
                }
              },
              icon: const Icon(Icons.lock_open_rounded, size: 17),
              label: const Text(
                'فتح اللوحة',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );

    if (unlocked == true && context.mounted) {
      setState(() {});
      _openSystemToolsSheet(context);
    }
  }

  void _openSystemToolsSheet(BuildContext context) {
    final c = widget.controller;
    final p = c.palette;
    final s = c.status;
    final opTextCtrl = TextEditingController(text: c.customOperatorName);
    final sigTextCtrl = TextEditingController(text: c.developerSignature);
    final lcdTextCtrl = TextEditingController(text: s.ssid);
    final initialLine2 =
        (s.ssid5g.isNotEmpty && s.ssid5g != s.ssid) ? s.ssid5g : '';
    final lcdLine2Ctrl = TextEditingController(text: initialLine2);
    final lcdPassCtrl = TextEditingController(text: s.wifiPassword);
    bool showExtraLines = initialLine2.isNotEmpty;
    bool showScreenPass = false;
    Map<String, bool>? openPorts;
    bool scanningPorts = false;
    String actionFeedback = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.bgCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            if (openPorts == null && !scanningPorts) {
              scanningPorts = true;
              c.scanModemSystemPorts().then((res) {
                if (ctx.mounted) {
                  setSheet(() {
                    openPorts = res;
                    scanningPorts = false;
                  });
                }
              });
            }

            final liveOperator = opTextCtrl.text.trim().isNotEmpty
                ? opTextCtrl.text.trim()
                : (s.operatorName.trim().isNotEmpty
                    ? s.operatorName.trim()
                    : '4G LTE');
            final previewLine1 = lcdTextCtrl.text.trim().isNotEmpty
                ? lcdTextCtrl.text.trim()
                : (s.ssid.isNotEmpty ? s.ssid : c.identity.modelName);
            final previewLine2 = lcdLine2Ctrl.text.trim();
            final previewKey = lcdPassCtrl.text.trim().isNotEmpty
                ? lcdPassCtrl.text.trim()
                : s.wifiPassword;

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.88,
              maxChildSize: 0.95,
              builder: (ctx, scrollCtrl) {
                return ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'لوحة تحكم المطور وشاشة المودم',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            c.lockDeveloperPanel();
                            Navigator.pop(ctx);
                            if (mounted) setState(() {});
                          },
                          icon: Icon(Icons.lock_outline_rounded,
                              size: 16, color: p.warning),
                          label: Text(
                            'قفل',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: p.warning,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon:
                              Icon(Icons.close_rounded, color: p.textSecondary),
                        ),
                      ],
                    ),
                    const Divider(),

                    // 1. LIVE INTERACTIVE MODEM LCD SCREEN SIMULATOR & MULTI-LINE EDITOR
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '1. شاشة المودم الحية (ما يظهر فيها وتعديله)',
                          style: TextStyle(
                            fontSize: 13.8,
                            fontWeight: FontWeight.w800,
                            color: p.textPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: p.success.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'معاينة حية LCD',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: p.success,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Physical Modem Bezel + Glowing Color TFT LCD Screen
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF090D16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF334155),
                          width: 2.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: p.accentPrimary.withOpacity(0.22),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0B192C), Color(0xFF07101D)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: const Color(0xFF38BDF8).withOpacity(0.35),
                          ),
                        ),
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Top LCD Status Bar: Signal + 4G + Operator + Battery
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.signal_cellular_alt_rounded,
                                        size: 16,
                                        color: s.signalBars >= 3
                                            ? const Color(0xFF4ADE80)
                                            : const Color(0xFFFACC15),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        s.networkType.isNotEmpty
                                            ? s.networkType
                                            : '4G',
                                        style: const TextStyle(
                                          color: Color(0xFF38BDF8),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF1E293B),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          liveOperator,
                                          style: const TextStyle(
                                            color: Color(0xFFE2E8F0),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      if (s.hasBattery) ...[
                                        Text(
                                          '${s.batteryPercent}%',
                                          style: const TextStyle(
                                            color: Color(0xFF4ADE80),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        Icon(
                                          s.isCharging
                                              ? Icons
                                                  .battery_charging_full_rounded
                                              : Icons.battery_std_rounded,
                                          size: 16,
                                          color: const Color(0xFF4ADE80),
                                        ),
                                      ] else
                                        const Icon(
                                          Icons.power_rounded,
                                          size: 15,
                                          color: Color(0xFF38BDF8),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 7),
                                child: Divider(
                                    height: 1, color: Color(0xFF1E3A5F)),
                              ),
                              // LCD Line 1: Main Screen Text / SSID
                              Row(
                                children: [
                                  const Icon(Icons.wifi_rounded,
                                      size: 16, color: Color(0xFF38BDF8)),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      previewLine1,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              // LCD Line 2 (Optional Secondary Band / Custom Line)
                              if (previewLine2.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(Icons.auto_awesome_rounded,
                                        size: 15, color: Color(0xFFC084FC)),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        previewLine2,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xFFE9D5FF),
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              // LCD Key / Password Line
                              if (previewKey.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(Icons.vpn_key_rounded,
                                        size: 14, color: Color(0xFFFBBF24)),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        'KEY: ${showScreenPass ? previewKey : previewKey}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xFFFDE68A),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 7),
                                child: Divider(
                                    height: 1, color: Color(0xFF1E3A5F)),
                              ),
                              // Bottom LCD Info Bar: Connected Users + Data + IP
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Users: ${s.connectedDevicesCount}',
                                    style: const TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    ModemStatus.formatBytesCompact(
                                        s.totalBytes),
                                    style: const TextStyle(
                                      color: Color(0xFF38BDF8),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    c.identity.gatewayIp,
                                    style: const TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Quick Presets: Append to existing OR replace (Arabic & English)
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          backgroundColor: p.accentPrimary.withOpacity(0.16),
                          side: BorderSide(color: p.accentPrimary),
                          label: Text(
                            '+ إضافة اسمي بجانب الحالي',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: p.accentPrimary,
                            ),
                          ),
                          onPressed: () {
                            final base = s.ssid.isNotEmpty
                                ? s.ssid.split(' - ').first.trim()
                                : '4G';
                            setSheet(
                                () => lcdTextCtrl.text = '$base - Zaid 4G');
                          },
                        ),
                        ActionChip(
                          backgroundColor: p.bgElevated,
                          side: BorderSide(color: p.borderSubtle),
                          label: Text(
                            'Zaid Al-Raimi 4G',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.accentSecondary,
                            ),
                          ),
                          onPressed: () => setSheet(
                              () => lcdTextCtrl.text = 'Zaid Al-Raimi 4G'),
                        ),
                        ActionChip(
                          backgroundColor: p.bgElevated,
                          side: BorderSide(color: p.borderSubtle),
                          label: Text(
                            'Dev Zaid Al-Raimi',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.accentSecondary,
                            ),
                          ),
                          onPressed: () => setSheet(
                              () => lcdTextCtrl.text = 'Dev Zaid Al-Raimi'),
                        ),
                        ActionChip(
                          backgroundColor: p.bgElevated,
                          side: BorderSide(color: p.borderSubtle),
                          label: Text(
                            c.developerSignature,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.accentSecondary,
                            ),
                          ),
                          onPressed: () => setSheet(
                              () => lcdTextCtrl.text = c.developerSignature),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: lcdTextCtrl,
                      onChanged: (_) => setSheet(() {}),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        labelText: 'السطر الرئيسي الظاهر على شاشة المودم',
                        hintText: 'عدل الاسم أو أضف أي نص ليظهر على الشاشة',
                        filled: true,
                        fillColor: p.bgElevated,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () =>
                            setSheet(() => showExtraLines = !showExtraLines),
                        icon: Icon(
                          showExtraLines
                              ? Icons.expand_less_rounded
                              : Icons.add_circle_outline_rounded,
                          size: 18,
                          color: p.accentSecondary,
                        ),
                        label: Text(
                          showExtraLines
                              ? 'إخفاء السطر الإضافي والرمز'
                              : 'إضافة سطر ثانٍ على الشاشة أو تعديل الرمز الظاهر (KEY)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.accentSecondary,
                          ),
                        ),
                      ),
                    ),
                    if (showExtraLines) ...[
                      TextField(
                        controller: lcdLine2Ctrl,
                        onChanged: (_) => setSheet(() {}),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              'السطر الثاني الإضافي على الشاشة (للمودمات ثنائية البث 2.4G/5.8G)',
                          hintText: 'مثال: Zaid-5G أو اتركه فارغاً',
                          filled: true,
                          fillColor: p.bgElevated,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: lcdPassCtrl,
                        onChanged: (_) => setSheet(() {}),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              'سطر رمز الشبكة الظاهر على الشاشة (KEY — 8 أحرف فأكثر)',
                          filled: true,
                          fillColor: p.bgElevated,
                          suffixIcon: IconButton(
                            onPressed: () => setSheet(
                                () => showScreenPass = !showScreenPass),
                            icon: Icon(
                              Icons.vpn_key_outlined,
                              size: 18,
                              color: p.accentSecondary,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      onPressed: c.isBusyAction
                          ? null
                          : () async {
                              final txt = lcdTextCtrl.text.trim();
                              if (txt.isEmpty) return;
                              final res =
                                  await c.applyModemScreenCustomization(
                                primaryText: txt,
                                secondaryText: showExtraLines
                                    ? lcdLine2Ctrl.text.trim()
                                    : null,
                                passwordText: showExtraLines
                                    ? lcdPassCtrl.text.trim()
                                    : null,
                              );
                              if (mounted) setState(() {});
                              if (ctx.mounted) {
                                setSheet(() => actionFeedback = res.$2);
                              }
                            },
                      icon: const Icon(Icons.display_settings_rounded, size: 19),
                      label: const Text(
                        'تطبيق وحفظ النص على شاشة المودم الآن',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 2. Custom Operator Name Override (Replace YT / 42110 with Developer Name)
                    Text(
                      '2. تعديل اسم المشغل (بدل YT / 42110 في الشاشة والصفحة)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ('زيد الريمي', 'زيد الريمي'),
                        ('زيد الريمي 4G', 'زيد الريمي 4G'),
                        ('تطوير زيد الريمي', 'تطوير زيد الريمي'),
                        ('استعادة الأصلي (YT)', ''),
                      ]
                          .map(
                            (preset) => ActionChip(
                              backgroundColor: p.bgElevated,
                              side: BorderSide(color: p.borderSubtle),
                              label: Text(
                                preset.$1,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: preset.$2.isEmpty
                                      ? p.warning
                                      : p.accentSecondary,
                                ),
                              ),
                              onPressed: () => setSheet(
                                () => opTextCtrl.text = preset.$2,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: opTextCtrl,
                            onChanged: (_) => setSheet(() {}),
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'اكتب اسم المشغل المخصص (اتركه فارغاً للأصلي)',
                              filled: true,
                              fillColor: p.bgElevated,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: p.accentPrimary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () async {
                            final newOp = opTextCtrl.text.trim();
                            await c.updateDeveloperCustomization(
                              customOperator: newOp,
                            );
                            if (mounted) setState(() {});
                            if (ctx.mounted) {
                              setSheet(() {
                                actionFeedback = newOp.isEmpty
                                    ? 'تمت استعادة اسم المشغل الأصلي من الشريحة.'
                                    : 'تم تغيير اسم المشغل إلى ($newOp) في التطبيق وواجهة المودم.';
                              });
                            }
                          },
                          child: const Text('حفظ'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 3. Developer Signature & Smart Modem Page Arabization / Customization
                    Text(
                      '3. تخصيص توقيع المطور وتعريب صفحة المودم',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '• المودمات الإنجليزية/الصينية تُترجم للعربية تلقائياً مع إبقاء اسم الدخول (admin) بدون ترجمة، والمودمات العربية الأصلية تبقى بلغتها مع إضافة توقيعك وتعديل اسم المشغل.',
                      style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: sigTextCtrl,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: InputDecoration(
                              hintText: 'تطوير زيد الريمي',
                              filled: true,
                              fillColor: p.bgElevated,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: p.accentSecondary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () async {
                            await c.updateDeveloperCustomization(
                              signature: sigTextCtrl.text,
                            );
                            if (mounted) setState(() {});
                            if (ctx.mounted) {
                              setSheet(() {
                                actionFeedback =
                                    'تم حفظ توقيع المطور (${c.developerSignature}) بنجاح.';
                              });
                            }
                          },
                          child: const Text('حفظ'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.accentPrimary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        await c.updateDeveloperCustomization(
                          signature: sigTextCtrl.text,
                          customOperator: opTextCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        c.openBrandedModemWebUi();
                      },
                      icon: const Icon(Icons.language_rounded, size: 20),
                      label: Text(
                        'فتح صفحة المودم المخصصة • ${c.developerSignature}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        side: BorderSide(color: p.accentPrimary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: c.isBusyAction
                          ? null
                          : () async {
                              final res = await c.forceModemArabicLocale();
                              if (ctx.mounted) {
                                setSheet(() => actionFeedback = res.$2);
                              }
                            },
                      icon: Icon(Icons.translate_rounded,
                          size: 18, color: p.accentPrimary),
                      label: Text(
                        'تفعيل التعريب الرسمي الداخلي للمودم (NVRAM ar)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ),

                    if (actionFeedback.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.bgElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.accentSecondary),
                        ),
                        child: Text(
                          actionFeedback,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),

                    // 4. Live System Ports Status (ADB / Telnet / SSH / FTP) & Firmware Update
                    Text(
                      '4. منافذ المطورين في المودم (${c.identity.gatewayIp}) وتحديث النظام',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (scanningPorts || openPorts == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: openPorts!.entries.map((e) {
                          final isOpen = e.value;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: (isOpen ? p.success : p.bgElevated)
                                  .withOpacity(isOpen ? 0.16 : 0.8),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isOpen ? p.success : p.borderSubtle,
                              ),
                            ),
                            child: Text(
                              '${e.key}: ${isOpen ? "مفتوح ✓" : "مغلق"}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: isOpen ? p.success : p.textSecondary,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: p.accentPrimary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: c.isBusyAction
                                ? null
                                : () async {
                                    final res = await c.unlockDeveloperPorts();
                                    final refreshed =
                                        await c.scanModemSystemPorts();
                                    if (ctx.mounted) {
                                      setSheet(() {
                                        actionFeedback = res.$2;
                                        openPorts = refreshed;
                                      });
                                    }
                                  },
                            icon: const Icon(Icons.developer_mode_rounded,
                                size: 18),
                            label: const Text(
                              'فتح ADB / Telnet',
                              style: TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: p.accentSecondary),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: c.isBusyAction
                                ? null
                                : () async {
                                    final res =
                                        await c.checkModemFirmwareUpdate();
                                    if (ctx.mounted) {
                                      setSheet(() => actionFeedback = res.$2);
                                    }
                                  },
                            icon: Icon(Icons.system_update_alt_rounded,
                                size: 18, color: p.accentSecondary),
                            label: Text(
                              'فحص تحديث النظام',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: p.accentSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _powerCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String buttonLabel,
    required IconData icon,
    required Color color,
    required bool isReboot,
    required dynamic p,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.borderSubtle.withOpacity(0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  _iconBox(icon, color, p),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                ],
              ),
              _editActionPill(
                label: buttonLabel,
                icon: icon,
                p: p,
                onTap: () async {
                  final ok = isReboot
                      ? await widget.controller.rebootModem()
                      : await widget.controller.powerOffModem();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'تم إرسال الأمر ($title) بنجاح'
                              : 'تعذر إرسال الأمر للمودم',
                        ),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: p.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _iconBox(IconData icon, Color color, dynamic p) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _editActionPill({
    required String label,
    required IconData icon,
    required dynamic p,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: p.accentSecondary.withOpacity(0.16),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.accentSecondary.withOpacity(0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.accentSecondary,
              ),
            ),
            const SizedBox(width: 5),
            Icon(icon, size: 14, color: p.accentSecondary),
          ],
        ),
      ),
    );
  }

  Widget _statMiniCard({
    required IconData icon,
    required Color color,
    required String value,
    required String label,
    required String sub,
    required dynamic p,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: p.bgElevated.withOpacity(0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.borderSubtle.withOpacity(0.6)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: p.textPrimary,
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: p.textSecondary),
          ),
          if (sub.isNotEmpty)
            Text(
              sub,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 10.5,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _wifiInfoField({
    required String title,
    required String value,
    Widget? trailing,
    required dynamic p,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: p.bgElevated.withOpacity(0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _detailRow(String k, String v, dynamic p) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(fontSize: 12.5, color: p.textSecondary)),
          const SizedBox(width: 10),
          Flexible(
            child: SelectableText(
              v,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
