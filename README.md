# مودم زيد (Modem Zaid) — إدارة ذكية وموحدة لمودمات يمن فورجي وسبيد فورجي والراوترات

تطبيق أندرويد أصيل مبني بـ **Flutter** يتعرف تلقائياً وبدقة على أي مودم أو راوتر متصل بالهاتف عبر الواي فاي (مع ربط كامل للعملية بشبكة الواي فاي عبر `ConnectivityManager` في أندرويد حتى عند تفعيل بيانات الهاتف الخلوية في نفس الوقت)، ويقوم بترجمة واجهاته ومميزاته وبروتوكولاته برمجياً إلى واجهة عربية موحدة وحقيقية 100%.

## أبرز المميزات المحدثة (v2.0.0)
- **دعم بروتوكولات وأجهزة جديدة وإصلاح توافق المودمات المستعصية**:
  - دعم المصادقة الثنائية (`Challenge Token cmd 232/100/99` و`Lua CGI`) لجميع مودمات `ZLT / Tozed` (`S10G, S25a, M30, M60m, M90 Pro, P28, X21`)، وبروتوكول `TP-Link MiFi` (`M7000, M7200, M7350, M7450, M7650`)، ومودمات `Tenda 4G`، و`D-Link / Realtek Boa`، ومودمات `ASR / Vortex / SAM` (`/cgi/login.cgi` و`XML Login`).
- **أدوات النظام والتحديث والمطورين (`ADB / Telnet / Firmware / LCD`)**:
  - فحص مباشر لمنافذ النظام المفتوحة في المودم (`ADB :5555`, `Telnet :23`, `SSH :22`, `FTP :21`)، وتفعيل وضع المطورين (`Unlock ADB / Telnet`) عن بُعد، وفحص تحديثات النظام (`OTA Firmware`)، وتخصيص الاسم الظاهر على شاشة المودم (`LCD`).
- **استخراج شامل لكافة خيارات المودم بدون أرقام وهمية (`Zero Fake Metrics`)**:
  - البطارية، تشغيل/إيقاف البيانات (`ON/OFF`)، تحديد السرعة (`Mbps`)، تثبيت الترددات (`Band Lock`)، شبكتا `2.4GHz` و`5GHz`، ضبط `APN`، تصفير العداد، وقراءة/إرسال/حذف رسائل `SMS`.

## البنية البرمجية
- `android_overrides/MainActivity.kt` & `lib/services/wifi_network_binder.dart`: قناة أندرويد الأصلية لقراءة بوابة الواي فاي الحقيقية وربط اتصال التطبيق بالواي فاي.
- `lib/models/modem_models.dart`: نماذج البيانات الموحدة وأنماط المصادقة (`ModemAuthMode`) وعائلات البروتوكولات (`ModemFamily`).
- `lib/services/smart_modem_profiler.dart`: محرك التحليل الذكي التلقائي لصفحات HTML وملفات JS.
- `lib/services/modem_detector.dart`: الفحص السريع والدقيق والتعرف الذكي على الشركة والطراز والبروتوكول.
- `lib/services/adapters/`: محولات البروتوكولات الحقيقية (`marvell_uapxc_adapter.dart`, `notion_mifi_adapter.dart`, `zte_goform_adapter.dart`, `tozed_zlt_adapter.dart`, `huawei_hilink_adapter.dart`, `universal_translator_adapter.dart`).
- `lib/services/app_controller.dart`: إدارة الجلسة، مراقبة تغيّر الواي فاي تلقائياً، ومنع تداخل بيانات المودمات.
- `lib/widgets/devices_manager_sheet.dart` & `lib/widgets/supported_modems_sheet.dart`: لوحة إدارة الأجهزة وقائمة المودمات المدعومة.
