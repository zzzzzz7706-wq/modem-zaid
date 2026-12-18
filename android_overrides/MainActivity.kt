// Copied over the generated MainActivity.kt by the GitHub Actions workflow.
// The `package` line is rewritten automatically to match the generated project.
package com.modemzaid.modem_zaid

import android.annotation.SuppressLint
import android.app.AlertDialog
import android.app.Dialog
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.http.SslError
import android.net.wifi.WifiManager
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.webkit.CookieManager
import android.webkit.HttpAuthHandler
import android.webkit.JsResult
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.net.Inet4Address

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "modemzaid/wifi_network"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getWifiInfo" -> {
                            val bind = call.argument<Boolean>("bind") ?: true
                            result.success(readWifiInfo(bind))
                        }
                        "unbind" -> {
                            connectivity().bindProcessToNetwork(null)
                            result.success(true)
                        }
                        "openBrandedWebUi" -> {
                            val url = call.argument<String>("url") ?: "http://192.168.43.1/"
                            val user = call.argument<String>("username") ?: "admin"
                            val pass = call.argument<String>("password") ?: "admin"
                            val sig = call.argument<String>("signature") ?: "تطوير زيد الريمي"
                            val customOp = call.argument<String>("customOperator") ?: ""
                            readWifiInfo(true)
                            runOnUiThread {
                                showBrandedWebUiDialog(url, user, pass, sig, customOp)
                            }
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("WIFI_NET", e.message, null)
                }
            }
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()

    @SuppressLint("SetJavaScriptEnabled")
    private fun showBrandedWebUiDialog(
        url: String,
        username: String,
        password: String,
        signature: String,
        customOperator: String
    ) {
        val dialog = Dialog(this, android.R.style.Theme_Black_NoTitleBar_Fullscreen)
        dialog.requestWindowFeature(Window.FEATURE_NO_TITLE)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#0D0B1E"))
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        // Top Branded Arabic Bar
        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(dp(12), dp(10), dp(12), dp(10))
            background = GradientDrawable(
                GradientDrawable.Orientation.RIGHT_LEFT,
                intArrayOf(Color.parseColor("#4C1D95"), Color.parseColor("#1E1B4B"))
            )
        }

        val titleCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val titleTv = TextView(this).apply {
            text = "واجهة المودم • $signature"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.DEFAULT_BOLD
        }
        val subTv = TextView(this).apply {
            text = url
            setTextColor(Color.parseColor("#C4B5FD"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
        }
        titleCol.addView(titleTv)
        titleCol.addView(subTv)

        var translateEnabled = true
        lateinit var webView: WebView

        fun pillBtn(label: String, bgHex: String, onClick: () -> Unit): TextView {
            return TextView(this).apply {
                text = label
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dp(10), dp(6), dp(10), dp(6))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor(bgHex))
                    cornerRadius = dp(10).toFloat()
                }
                val lp = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                )
                lp.marginStart = dp(6)
                layoutParams = lp
                setOnClickListener { onClick() }
            }
        }

        lateinit var langToggleBtn: TextView
        langToggleBtn = pillBtn("التعريب: ذكي", "#059669") {
            translateEnabled = !translateEnabled
            langToggleBtn.text = if (translateEnabled) "التعريب: ذكي" else "الأصلي"
            (langToggleBtn.background as? GradientDrawable)?.setColor(
                Color.parseColor(if (translateEnabled) "#059669" else "#475569")
            )
            webView.reload()
        }

        val refreshBtn = pillBtn("تحديث ↻", "#2563EB") {
            webView.reload()
        }

        val closeBtn = pillBtn("إغلاق ✕", "#DC2626") {
            try {
                webView.destroy()
            } catch (_: Exception) {}
            dialog.dismiss()
        }

        header.addView(titleCol)
        header.addView(langToggleBtn)
        header.addView(refreshBtn)
        header.addView(closeBtn)

        val progress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 100
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(3)
            )
        }

        webView = WebView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.databaseEnabled = true
            settings.useWideViewPort = true
            settings.loadWithOverviewMode = true
            settings.builtInZoomControls = true
            settings.displayZoomControls = false
            settings.mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
            settings.cacheMode = WebSettings.LOAD_NO_CACHE
        }

        val cm = CookieManager.getInstance()
        cm.setAcceptCookie(true)
        cm.setAcceptThirdPartyCookies(webView, true)

        var httpAuthAttempts = 0
        val jsPayload = buildArabizerScript(username, password, signature, customOperator)

        webView.webViewClient = object : WebViewClient() {
            override fun onReceivedHttpAuthRequest(
                view: WebView?,
                handler: HttpAuthHandler?,
                host: String?,
                realm: String?
            ) {
                if (httpAuthAttempts < 2 && handler != null) {
                    httpAuthAttempts++
                    handler.proceed(username.ifEmpty { "admin" }, password)
                } else {
                    super.onReceivedHttpAuthRequest(view, handler, host, realm)
                }
            }

            override fun onReceivedSslError(
                view: WebView?,
                handler: SslErrorHandler?,
                error: SslError?
            ) {
                val errUrl = error?.url ?: ""
                if (errUrl.contains("192.168.") ||
                    errUrl.contains("10.") ||
                    errUrl.contains("172.")
                ) {
                    handler?.proceed()
                } else {
                    super.onReceivedSslError(view, handler, error)
                }
            }

            override fun onPageFinished(view: WebView?, loadedUrl: String?) {
                super.onPageFinished(view, loadedUrl)
                subTv.text = loadedUrl ?: url
                if (translateEnabled) {
                    view?.evaluateJavascript(jsPayload, null)
                } else {
                    val badgeOnly = buildSignatureOnlyScript(signature, customOperator)
                    view?.evaluateJavascript(badgeOnly, null)
                }
            }
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                progress.progress = newProgress
                progress.visibility = if (newProgress >= 100) View.GONE else View.VISIBLE
            }

            override fun onJsAlert(
                view: WebView?,
                url: String?,
                message: String?,
                result: JsResult?
            ): Boolean {
                AlertDialog.Builder(this@MainActivity)
                    .setTitle(signature)
                    .setMessage(message ?: "")
                    .setPositiveButton("موافق") { _, _ -> result?.confirm() }
                    .setOnCancelListener { result?.cancel() }
                    .show()
                return true
            }

            override fun onJsConfirm(
                view: WebView?,
                url: String?,
                message: String?,
                result: JsResult?
            ): Boolean {
                AlertDialog.Builder(this@MainActivity)
                    .setTitle(signature)
                    .setMessage(message ?: "")
                    .setPositiveButton("نعم") { _, _ -> result?.confirm() }
                    .setNegativeButton("إلغاء") { _, _ -> result?.cancel() }
                    .setOnCancelListener { result?.cancel() }
                    .show()
                return true
            }
        }

        dialog.setOnKeyListener { _, keyCode, event ->
            if (keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                if (webView.canGoBack()) {
                    webView.goBack()
                } else {
                    try {
                        webView.destroy()
                    } catch (_: Exception) {}
                    dialog.dismiss()
                }
                true
            } else {
                false
            }
        }

        root.addView(header)
        root.addView(progress)
        root.addView(webView)
        dialog.setContentView(root)
        dialog.show()
        webView.loadUrl(url)
    }

    private fun buildSignatureOnlyScript(signature: String, customOperator: String): String {
        val sigJson = JSONObject.quote("مودم زيد 4G • $signature")
        val opJson = JSONObject.quote(customOperator.trim())
        return """
            (function() {
              if (!document.getElementById('mz_zaid_banner')) {
                var b = document.createElement('div');
                b.id = 'mz_zaid_banner';
                b.textContent = $sigJson;
                b.style.cssText = 'background:linear-gradient(90deg,#312e81,#6d28d9);color:#fff;text-align:center;padding:7px 12px;font-weight:bold;font-size:13px;font-family:sans-serif;z-index:2147483647;position:relative;direction:rtl;box-shadow:0 2px 8px rgba(0,0,0,0.3);';
                if (document.body) document.body.insertBefore(b, document.body.firstChild);
              }
              var customOp = $opJson;
              if (customOp && document.body) {
                var w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null, false);
                var n;
                while ((n = w.nextNode())) {
                  var t = (n.nodeValue || '').trim();
                  if (t === 'YT' || t === '42110' || t === 'Yemen 4G' || t === 'Yemen Telecom' || t === 'CHN-CT') {
                    n.nodeValue = ' ' + customOp + ' ';
                  }
                }
              }
            })();
        """.trimIndent()
    }

    private fun buildArabizerScript(
        username: String,
        password: String,
        signature: String,
        customOperator: String
    ): String {
        val userJson = JSONObject.quote(username.ifEmpty { "admin" })
        val passJson = JSONObject.quote(password)
        val sigJson = JSONObject.quote(signature)
        val headerJson = JSONObject.quote("مودم زيد 4G • $signature")
        val customOpJson = JSONObject.quote(customOperator.trim())
        return """
            (function() {
              if (window.__mzZaidInstalled) {
                if (window.__mzRunTranslate) window.__mzRunTranslate();
                return;
              }
              window.__mzZaidInstalled = true;

              // Never translate 'admin', 'root', or 'user' so login username fields never break!
              var dict = {
                "home": "الرئيسية",
                "status": "حالة المودم",
                "device info": "معلومات الجهاز",
                "device information": "معلومات الجهاز",
                "system info": "معلومات النظام",
                "quick settings": "إعدادات سريعة",
                "quick setup": "إعداد سريع",
                "network settings": "إعدادات الشبكة",
                "network": "الشبكة",
                "internet": "الإنترنت",
                "wan settings": "إعدادات الاتصال",
                "dial-up": "الاتصال الخلوي",
                "mobile network": "شبكة الجوال",
                "mobile data": "بيانات الهاتف",
                "data roaming": "التجوال",
                "roaming": "التجوال",
                "apn": "نقطة الوصول APN",
                "apn settings": "إعدادات نقطة الوصول",
                "band selection": "تثبيت الترددات",
                "frequency band": "نطاق التردد",
                "network selection": "اختيار الشبكة",
                "connection mode": "وضع الاتصال",
                "speed limit": "تحديد السرعة",
                "rate limit": "تحديد السرعة",
                "wifi settings": "إعدادات الواي فاي",
                "wi-fi settings": "إعدادات الواي فاي",
                "wlan settings": "إعدادات الواي فاي",
                "wlan": "الواي فاي",
                "wireless": "الشبكة اللاسلكية",
                "wireless settings": "إعدادات الواي فاي",
                "basic settings": "الإعدادات الأساسية",
                "advanced settings": "الإعدادات المتقدمة",
                "advanced": "متقدم",
                "ssid": "اسم الشبكة (SSID)",
                "ssid broadcast": "ظهور اسم الشبكة",
                "security mode": "نوع الحماية",
                "passphrase": "كلمة مرور الواي فاي",
                "wifi password": "كلمة مرور الواي فاي",
                "max clients": "الحد الأقصى للأجهزة",
                "maximum clients": "الحد الأقصى للأجهزة",
                "mac filter": "فلتر وحظر الأجهزة",
                "mac filtering": "حظر الأجهزة (MAC)",
                "blacklist": "قائمة الحظر",
                "whitelist": "القائمة المسموحة",
                "connected devices": "الأجهزة المتصلة",
                "device management": "إدارة الأجهزة",
                "access device": "الأجهزة المتصلة",
                "dhcp": "توزيع العناوين DHCP",
                "lan settings": "إعدادات البوابة LAN",
                "router": "الراوتر",
                "statistics": "إحصائيات البيانات",
                "traffic statistics": "إحصائيات الاستهلاك",
                "data usage": "استهلاك البيانات",
                "clear": "تصفير",
                "reset counter": "تصفير العداد",
                "sms": "الرسائل القصيرة",
                "short message": "الرسائل القصيرة",
                "message": "الرسائل",
                "inbox": "صندوق الوارد",
                "outbox": "الصادر",
                "draft": "المسودات",
                "new message": "رسالة جديدة",
                "send": "إرسال",
                "delete": "حذف",
                "phonebook": "دليل الهاتف",
                "ussd": "استعلام USSD",
                "update": "تحديث النظام",
                "firmware update": "تحديث نظام المودم",
                "upgrade": "ترقية النظام",
                "system": "النظام",
                "management": "الإدارة",
                "administration": "إدارة المودم",
                "modify password": "تغيير كلمة المرور",
                "change password": "تغيير كلمة المرور",
                "username": "اسم المستخدم",
                "user name": "اسم المستخدم",
                "password": "كلمة المرور",
                "current password": "كلمة المرور الحالية",
                "new password": "كلمة المرور الجديدة",
                "confirm password": "تأكيد كلمة المرور",
                "login": "تسجيل الدخول",
                "log in": "تسجيل الدخول",
                "logout": "تسجيل الخروج",
                "log out": "تسجيل الخروج",
                "reboot": "إعادة التشغيل",
                "restart": "إعادة التشغيل",
                "reset": "استعادة ضبط المصنع",
                "factory reset": "استعادة ضبط المصنع",
                "restore": "استعادة",
                "backup": "نسخ احتياطي",
                "power off": "إيقاف التشغيل",
                "shutdown": "إيقاف التشغيل",
                "power saving": "توفير الطاقة",
                "apply": "حفظ وتطبيق",
                "save": "حفظ",
                "cancel": "إلغاء",
                "ok": "موافق",
                "enable": "تفعيل",
                "disable": "تعطيل",
                "enabled": "مفعل",
                "disabled": "معطل",
                "auto": "تلقائي",
                "manual": "يدوي",
                "connect": "اتصال",
                "disconnect": "فصل الاتصال",
                "connected": "متصل",
                "disconnected": "غير متصل",
                "connecting": "جاري الاتصال...",
                "battery": "البطارية",
                "charging": "جاري الشحن",
                "signal": "الإشارة",
                "signal strength": "قوة الإشارة",
                "operator": "مزود الخدمة",
                "no service": "لا توجد تغطية",
                "sim card": "الشريحة",
                "ip address": "عنوان IP",
                "mac address": "عنوان MAC",
                "software version": "إصدار النظام",
                "firmware version": "إصدار النظام",
                "hardware version": "إصدار العتاد",
                "uptime": "وقت التشغيل",
                "help": "مساعدة",
                "防火墙": "جدار الحماية",
                "首页": "الرئيسية",
                "设置": "الإعدادات",
                "短信": "الرسائل",
                "登录": "تسجيل الدخول",
                "密码": "كلمة المرور",
                "用户名": "اسم المستخدم",
                "确定": "موافق",
                "取消": "إلغاء",
                "已连接": "متصل",
                "未连接": "غير متصل"
              };

              var customOp = $customOpJson;

              function ensureBanner() {
                if (!document.body) return;
                if (!document.getElementById('mz_zaid_banner')) {
                  var topBar = document.createElement('div');
                  topBar.id = 'mz_zaid_banner';
                  topBar.textContent = $headerJson;
                  topBar.style.cssText = 'background:linear-gradient(90deg,#312e81,#7c3aed);color:#ffffff;text-align:center;padding:7px 12px;font-weight:bold;font-size:13px;font-family:sans-serif;z-index:2147483647;position:relative;direction:rtl;letter-spacing:0.3px;box-shadow:0 2px 8px rgba(0,0,0,0.28);';
                  document.body.insertBefore(topBar, document.body.firstChild);
                }
                if (!document.getElementById('mz_zaid_footer')) {
                  var ft = document.createElement('div');
                  ft.id = 'mz_zaid_footer';
                  ft.textContent = $sigJson;
                  ft.style.cssText = 'position:fixed;bottom:6px;left:10px;background:rgba(49,46,129,0.92);color:#e9d5ff;padding:4px 10px;border-radius:12px;font-size:11px;font-weight:bold;font-family:sans-serif;z-index:2147483647;direction:rtl;pointer-events:none;border:1px solid rgba(196,181,253,0.4);';
                  document.body.appendChild(ft);
                }
              }

              var autoFilled = false;
              function tryAutofillLogin() {
                var txtInputs = document.querySelectorAll('input[type="text"], input:not([type])');
                for (var j = 0; j < txtInputs.length; j++) {
                  var idn = ((txtInputs[j].id || '') + ' ' + (txtInputs[j].name || '')).toLowerCase();
                  if (idn.indexOf('user') !== -1 || idn.indexOf('usr') !== -1 || idn.indexOf('account') !== -1) {
                    // Ensure ASCII username ('admin') and repair if anything translated it
                    if (!txtInputs[j].value || txtInputs[j].value.indexOf('المدير') !== -1) {
                      txtInputs[j].value = $userJson;
                      txtInputs[j].dispatchEvent(new Event('input', {bubbles: true}));
                      txtInputs[j].dispatchEvent(new Event('change', {bubbles: true}));
                    }
                  }
                }
                if (autoFilled) return;
                var pwInputs = document.querySelectorAll('input[type="password"]');
                if (pwInputs.length > 0) {
                  for (var i = 0; i < pwInputs.length; i++) {
                    if (!pwInputs[i].value && $passJson) {
                      pwInputs[i].value = $passJson;
                      pwInputs[i].dispatchEvent(new Event('input', {bubbles: true}));
                      pwInputs[i].dispatchEvent(new Event('change', {bubbles: true}));
                      autoFilled = true;
                    }
                  }
                }
              }

              function isPageAlreadyArabic() {
                if (!document.body) return false;
                var cloneTxt = (document.body.innerText || '').replace($headerJson, '').replace($sigJson, '');
                var arMatches = cloneTxt.match(/[\u0600-\u06FF]/g);
                return arMatches && arMatches.length > 28;
              }

              function replaceOperatorText(raw) {
                if (!customOp || !raw) return null;
                var t = raw.trim();
                if (t === 'YT' || t === '42110' || t === 'Yemen 4G' || t === 'Yemen4G' || t === 'Yemen Telecom' || t === 'يمن فورجي' || t === 'CHN-CT' || t === '中国电信') {
                  return customOp;
                }
                if (t.indexOf('FDD_LTE 42110') !== -1) {
                  return t.replace('42110', customOp);
                }
                if (t.indexOf('FDD_LTE YT') !== -1) {
                  return t.replace('YT', customOp);
                }
                return null;
              }

              function translateText(raw, skipDict) {
                if (!raw) return null;
                var opRep = replaceOperatorText(raw);
                if (opRep) return opRep;
                var trimmed = raw.replace(/\s+/g, ' ').trim();
                if (!trimmed || trimmed.length > 45) return null;
                var clean = trimmed.replace(/[:：>»]+${'$'}/, '').trim().toLowerCase();
                if (clean === 'admin' || clean === 'root' || clean === 'user') return null;
                if (clean.indexOf('copyright') !== -1 || clean.indexOf('all rights reserved') !== -1 || trimmed.indexOf('حقوق الطبع') !== -1) {
                  return $sigJson;
                }
                if (skipDict) return null;
                if (dict.hasOwnProperty(clean)) {
                  var suffix = trimmed.slice(-1) === ':' || trimmed.slice(-1) === '：' ? ':' : '';
                  return dict[clean] + suffix;
                }
                return null;
              }

              function runTranslate() {
                ensureBanner();
                tryAutofillLogin();
                if (!document.body) return;
                // Only run English->Arabic dictionary when the modem page is NOT already Arabic!
                var alreadyAr = isPageAlreadyArabic();

                var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null, false);
                var node;
                while ((node = walker.nextNode())) {
                  var p = node.parentNode;
                  if (!p) continue;
                  var tag = (p.tagName || '').toUpperCase();
                  // Never modify form values/options/scripts/editable nodes
                  if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'TEXTAREA' || tag === 'INPUT' || tag === 'OPTION' || tag === 'SELECT') continue;
                  if (p.isContentEditable) continue;
                  if (p.id === 'mz_zaid_banner' || p.id === 'mz_zaid_footer') continue;
                  var pid = ((p.id || '') + ' ' + (p.className || '')).toLowerCase();
                  if (pid.indexOf('user') !== -1 || pid.indexOf('account') !== -1) {
                    if ((node.nodeValue || '').trim().toLowerCase() === 'admin') continue;
                  }
                  var rep = translateText(node.nodeValue, alreadyAr);
                  if (rep && node.nodeValue.trim() !== rep.trim()) {
                    node.nodeValue = ' ' + rep + ' ';
                  }
                }

                if (!alreadyAr) {
                  var btns = document.querySelectorAll('input[type="button"], input[type="submit"], input[type="reset"]');
                  for (var i = 0; i < btns.length; i++) {
                    var el = btns[i];
                    if (el.value) {
                      var rv = translateText(el.value, false);
                      if (rv) el.value = rv;
                    }
                  }
                }
              }

              window.__mzRunTranslate = runTranslate;
              runTranslate();

              var timer = null;
              var obs = new MutationObserver(function() {
                if (timer) clearTimeout(timer);
                timer = setTimeout(runTranslate, 350);
              });
              if (document.body) {
                obs.observe(document.body, {childList: true, subtree: true});
              }
              setInterval(runTranslate, 2200);
            })();
        """.trimIndent()
    }

    private fun connectivity(): ConnectivityManager =
        applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    @Suppress("DEPRECATION")
    private fun findWifiNetwork(cm: ConnectivityManager): Network? {
        var fallbackWifi: Network? = null
        for (net in cm.allNetworks) {
            val caps = cm.getNetworkCapabilities(net) ?: continue
            if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue
            if (!caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)) continue
            if (fallbackWifi == null) fallbackWifi = net
            val lp = cm.getLinkProperties(net)
            val hasV4 = lp?.linkAddresses?.any { it.address is Inet4Address } == true
            if (hasV4) return net
        }
        return fallbackWifi
    }

    private fun intToIp(v: Int): String =
        "${v and 0xff}.${(v shr 8) and 0xff}.${(v shr 16) and 0xff}.${(v shr 24) and 0xff}"

    private fun readWifiInfo(bind: Boolean): Map<String, Any?> {
        val cm = connectivity()
        val out = HashMap<String, Any?>()
        val net = findWifiNetwork(cm)
        if (net == null) {
            if (bind) {
                try {
                    cm.bindProcessToNetwork(null)
                } catch (ignored: Exception) {
                }
            }
            out["connected"] = false
            return out
        }
        out["connected"] = true

        var gateway: String? = null
        var localIp: String? = null
        val dns = ArrayList<String>()
        val lp = cm.getLinkProperties(net)
        if (lp != null) {
            for (route in lp.routes) {
                val gw = route.gateway
                if (route.isDefaultRoute && gw is Inet4Address) {
                    val host = gw.hostAddress
                    if (host != null && host != "0.0.0.0") {
                        gateway = host
                        break
                    }
                }
            }
            if (gateway == null) {
                for (route in lp.routes) {
                    val gw = route.gateway
                    if (gw is Inet4Address) {
                        val host = gw.hostAddress
                        if (host != null && host != "0.0.0.0") {
                            gateway = host
                            break
                        }
                    }
                }
            }
            for (la in lp.linkAddresses) {
                val addr = la.address
                if (addr is Inet4Address) {
                    localIp = addr.hostAddress
                    break
                }
            }
            for (d in lp.dnsServers) {
                if (d is Inet4Address) {
                    val host = d.hostAddress
                    if (host != null) dns.add(host)
                }
            }
        }

        if (gateway == null || localIp == null) {
            try {
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                @Suppress("DEPRECATION")
                val dhcp = wm.dhcpInfo
                if (dhcp != null) {
                    if (gateway == null && dhcp.gateway != 0) gateway = intToIp(dhcp.gateway)
                    if (localIp == null && dhcp.ipAddress != 0) localIp = intToIp(dhcp.ipAddress)
                }
            } catch (ignored: Exception) {
            }
        }

        if (gateway == null && localIp != null) {
            val parts = localIp.split(".")
            if (parts.size == 4 && (parts[0] == "192" || parts[0] == "10" || parts[0] == "172")) {
                gateway = "${parts[0]}.${parts[1]}.${parts[2]}.1"
            }
        }

        out["gateway"] = gateway
        out["localIp"] = localIp
        out["dns"] = dns
        out["bound"] = if (bind) cm.bindProcessToNetwork(net) else false
        return out
    }
}
