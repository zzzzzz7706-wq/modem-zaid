# مودم زيد (Modem Zaid) — إدارة ذكية وموحدة لمودمات يمن فورجي وسبيد فورجي والراوترات

تطبيق أندرويد أصيل مبني بـ **Flutter** يتعرف تلقائياً وبدقة على أي مودم أو راوتر متصل بالهاتف عبر الواي فاي (مع ربط كامل للعملية بشبكة الواي فاي عبر `ConnectivityManager` في أندرويد حتى عند تفعيل بيانات الهاتف الخلوية في نفس الوقت)، ويقوم بترجمة واجهاته ومميزاته وبروتوكولاته برمجياً إلى واجهة عربية موحدة وحقيقية 100%.

## أبرز المميزات المحدثة (v1.9.0)
- **استخراج شامل لكافة خيارات المودم (`Full Modem Options & JS Goform Auto-Extractor`)**:
  - يقرأ التطبيق ملفات سكربتات المودم وبروتوكولاته تلقائياً بعد الدخول ليعرض كافة الخيارات الموجودة فعلياً في المودم دون نقص: البطارية (`battery_pers` / `%`)، تشغيل وإيقاف بيانات الشبكة (`WAN ON/OFF`)، تحديد حدود السرعة (`Speed Limit Mbps`)، قراءة وتثبيت الترددات (`Band Lock B3/...`)، شبكتا الواي فاي `2.4GHz` و`5GHz / 5.8GHz`، ضبط نقطة الوصول (`APN`)، تصفير عداد البيانات، وإرسال وحذف رسائل `SMS`.
- **إظهار الميزات المدعومة فقط ومنع الأرقام الوهمية 100% (`Zero Fake Metrics`)**:
  - إخفاء تام لأي قسم غير موجود في المودم المتصل وحظر بوابات شبكات الكروت (`MikroTik Hotspot`).
- **دعم أصيل وكامل لمودمات StarSpeed و Vortex و SAM وجميع مودمات يمن فورجي**:
  - توافقية شاملة مع `StarSpeed` (`MF600`, `850 Pro`)، و`Vortex` (الجيل 1–4، `M47`, `M49`, `Power`)، و`SAM` (`M50`, `M50 Pro`)، و`Huawei SCRAM-SHA-256`، و`ZTE` (`MF293N`, `MF937`, `U10s Pro`)، و`Olax` (`MF982`, `MT80`, `MT80 Pro`)، و`ZLT`، و`Alcatel / JRD`.

## البنية البرمجية
- `android_overrides/MainActivity.kt` & `lib/services/wifi_network_binder.dart`: قناة أندرويد الأصلية لقراءة بوابة الواي فاي الحقيقية وربط اتصال التطبيق بالواي فاي.
- `lib/models/modem_models.dart`: نماذج البيانات الموحدة وأنماط المصادقة (`ModemAuthMode`) وعائلات البروتوكولات (`ModemFamily`).
- `lib/services/smart_modem_profiler.dart`: محرك التحليل الذكي التلقائي لصفحات HTML وملفات JS.
- `lib/services/modem_detector.dart`: الفحص السريع والدقيق والتعرف الذكي على الشركة والطراز والبروتوكول.
- `lib/services/adapters/`: محولات البروتوكولات الحقيقية (`marvell_uapxc_adapter.dart`, `notion_mifi_adapter.dart`, `zte_goform_adapter.dart`, `tozed_zlt_adapter.dart`, `huawei_hilink_adapter.dart`, `universal_translator_adapter.dart`).
- `lib/services/app_controller.dart`: إدارة الجلسة، مراقبة تغيّر الواي فاي تلقائياً، ومنع تداخل بيانات المودمات.
- `lib/widgets/devices_manager_sheet.dart` & `lib/widgets/supported_modems_sheet.dart`: لوحة إدارة الأجهزة وقائمة المودمات المدعومة.
