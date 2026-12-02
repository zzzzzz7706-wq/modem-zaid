# مودم زيد (Modem Zaid) — إدارة ذكية وموحدة لمودمات يمن فورجي وسبيد فورجي والراوترات

تطبيق أندرويد أصيل مبني بـ **Flutter** يتعرف تلقائياً وبدقة على أي مودم أو راوتر متصل بالهاتف عبر الواي فاي (مع ربط كامل للعملية بشبكة الواي فاي عبر `ConnectivityManager` في أندرويد حتى عند تفعيل بيانات الهاتف الخلوية في نفس الوقت)، ويقوم بترجمة واجهاته ومميزاته وبروتوكولاته برمجياً إلى واجهة عربية موحدة وحقيقية 100%.

## أبرز المميزات المحدثة (v1.7.0)
- **مصادقة حقيقية صارمة 100% وحظر شبكات الكروت (`Hotspot`)**:
  - إلغاء أي دخول افتراضي غير موثق، واكتشاف بوابات شبكات الكروت (`MikroTik Hotspot` وغيرها) وتنبيه المستخدم مباشرة، والتحقق الفعلي من نجاح الجلسة وقراءة بيانات المودم قبل فتح لوحة التحكم.
- **سرعة فائقة 4× في الفحص وتسجيل الدخول (`Parallel Fingerprinting`)**:
  - فحص متوازٍ وفوري للبوابة النشطة وجميع البروتوكولات بالتزامن خلال أقل من ثانيتين، وتجاوز إعادة الفحص المتكرر عند ثبات اتصال الواي فاي.
- **دعم شامل لجميع مودمات يمن فورجي والراوترات**:
  - دعم بروتوكول `SCRAM-SHA-256` الحديث لمودمات `Huawei B535 / E5783 / Brovi / Soyealink` والـ `EMUI JSON`.
  - استعلامات مقسمة ومرنة وقراءة الرسائل والتحكم الكامل لمودمات `ZTE` (`MF293N`, `MF937`, `U10s Pro`)، و`StarSpeed` (`MF600`, `850 Pro`, `OSYSTEL`)، و`Olax` (`MF982`, `MT80`, `MT80 Pro`)، و`ZLT` (`M90 Pro`, `M90M`, `M60m`, `S25a`)، و`Vortex` (الجيل 1–4 و`Power`)، و`SAM` (`M50`, `M50 Pro`)، و`Cool 4G`، و`WeGo`، و`Falcon`، و`Jeep 4G`، و`Opera 4G`، و`Jetpack`، و`UniFi 4G`.

## البنية البرمجية
- `android_overrides/MainActivity.kt` & `lib/services/wifi_network_binder.dart`: قناة أندرويد الأصلية لقراءة بوابة الواي فاي الحقيقية وربط اتصال التطبيق بالواي فاي.
- `lib/models/modem_models.dart`: نماذج البيانات الموحدة وأنماط المصادقة (`ModemAuthMode`) وعائلات البروتوكولات (`ModemFamily`).
- `lib/services/smart_modem_profiler.dart`: محرك التحليل الذكي التلقائي لصفحات HTML وملفات JS.
- `lib/services/modem_detector.dart`: الفحص السريع والدقيق والتعرف الذكي على الشركة والطراز والبروتوكول.
- `lib/services/adapters/`: محولات البروتوكولات الحقيقية (`marvell_uapxc_adapter.dart`, `notion_mifi_adapter.dart`, `zte_goform_adapter.dart`, `tozed_zlt_adapter.dart`, `huawei_hilink_adapter.dart`, `universal_translator_adapter.dart`).
- `lib/services/app_controller.dart`: إدارة الجلسة، مراقبة تغيّر الواي فاي تلقائياً، ومنع تداخل بيانات المودمات.
- `lib/widgets/devices_manager_sheet.dart` & `lib/widgets/supported_modems_sheet.dart`: لوحة إدارة الأجهزة وقائمة المودمات المدعومة.
