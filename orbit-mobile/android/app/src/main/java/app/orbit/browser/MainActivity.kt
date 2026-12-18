package app.orbit.browser

import android.annotation.SuppressLint
import android.app.Activity
import android.app.DownloadManager
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Message
import android.view.Gravity
import android.view.View
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.URLUtil
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import org.json.JSONObject
import java.io.File

/**
 * Orbit for Android. Same shape as the Windows app: one WebView draws the Orbit UI (mobile.html, or the welcome page
 * on first run) and every planet (tab) is its own WebView laid between the top and bottom edges of the UI.
 *
 * Window insets: the app draws edge to edge. The system bars, display cutout and keyboard are read as real window
 * insets and applied as padding to the content container, so nothing sits under the status bar, the navigation
 * bar (gesture or buttons) or the keyboard. The colour strip behind the navigation bar matches the Orbit toolbar.
 */
class MainActivity : Activity() {
    private lateinit var outer: FrameLayout
    private lateinit var navBg: View
    private lateinit var content: FrameLayout
    private lateinit var chrome: WebView
    private val pages = HashMap<Int, WebView>()
    private var topPx = 0
    private var bottomPx = 0
    private var welcomeMode = false
    private var pendingUrl: String? = null
    private var fileCallback: ValueCallback<Array<Uri>>? = null
    private val stateFile by lazy { File(filesDir, "state.json") }

    private fun q(s: String?): String = JSONObject.quote(s ?: "")
    private fun toChrome(js: String) = runOnUiThread { chrome.evaluateJavascript(js, null) }
    private fun asset(name: String) = assets.open(name).bufferedReader().use { it.readText() }
    private fun readState(): JSONObject = try { JSONObject(stateFile.readText()) } catch (e: Exception) { JSONObject() }
    private fun setupDone() = readState().optJSONObject("S")?.optBoolean("setup", false) ?: false

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false

        outer = FrameLayout(this).apply { setBackgroundColor(Color.parseColor("#141A24")) }
        navBg = View(this).apply { setBackgroundColor(Color.parseColor("#141A24")) }
        outer.addView(navBg, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, 0, Gravity.BOTTOM))
        content = FrameLayout(this)
        outer.addView(content, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
        setContentView(outer)

        // proper window insets: status bar, navigation/gesture bar, display cutout and keyboard
        ViewCompat.setOnApplyWindowInsetsListener(outer) { _, insets ->
            val bars = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout() or WindowInsetsCompat.Type.ime()
            )
            content.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            val lp = navBg.layoutParams
            lp.height = bars.bottom
            navBg.layoutParams = lp
            WindowInsetsCompat.CONSUMED
        }

        chrome = WebView(this)
        chrome.setBackgroundColor(Color.TRANSPARENT)
        chrome.settings.javaScriptEnabled = true
        chrome.settings.domStorageEnabled = true
        chrome.settings.allowFileAccess = false
        chrome.settings.allowContentAccess = false
        chrome.settings.setSupportZoom(false)
        chrome.addJavascriptInterface(Bridge(), "AndroidIpc") // only ever exposed to Orbit's own local UI
        chrome.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(v: WebView, req: WebResourceRequest) = true // the UI never navigates away
            override fun onPageFinished(v: WebView, url: String?) {
                pendingUrl?.let { toChrome("window.orbit&&orbit.open(${q(it)})"); pendingUrl = null }
            }
        }
        content.addView(chrome, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))

        pendingUrl = intent?.data?.toString()
        loadChrome(!setupDone())
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val u = intent.data?.toString() ?: return
        if (welcomeMode) pendingUrl = u else toChrome("window.orbit&&orbit.open(${q(u)})")
    }

    // ---------- the Orbit UI ----------
    private fun assemble(html: String) =
        html.replace("/*SHARED_CSS*/", asset("shared.css")).replace("/*SHARED_JS*/", asset("shared.js") + "\n" + asset("sync.js"))

    private fun loadChrome(welcome: Boolean) {
        clearPages()
        welcomeMode = welcome
        var html = assemble(asset(if (welcome) "welcome.html" else "mobile.html"))
        if (welcome) html = html.replace("</head>", "<style>${asset("welcome-mobile.css")}</style></head>")
        val state = readState().toString().replace("</", "<\\/")
        val shim = "<script>window.__platform='android';window.__device='Android';" +
            "window.ipc={postMessage:function(s){AndroidIpc.post(s)}};window.__state=$state;</script>"
        html = html.replaceFirst("<head>", "<head>$shim")
        chrome.loadDataWithBaseURL("https://orbit.local/", html, "text/html", "utf-8", null)
    }

    private fun applyBars(top: String, bottom: String, dark: Boolean) {
        try {
            outer.setBackgroundColor(Color.parseColor(top))
            navBg.setBackgroundColor(Color.parseColor(bottom))
        } catch (e: Exception) { /* keep the previous colours */ }
        val c = WindowInsetsControllerCompat(window, window.decorView)
        c.isAppearanceLightStatusBars = !dark
        c.isAppearanceLightNavigationBars = !dark
    }

    // ---------- planets ----------
    private fun pageParams() = FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT)
        .apply { topMargin = topPx; bottomMargin = bottomPx }

    private fun clearPages() {
        pages.values.forEach { content.removeView(it); it.destroy() }
        pages.clear()
    }

    private fun showPage(id: Int?) {
        pages.forEach { (pid, w) -> w.visibility = if (pid == id) View.VISIBLE else View.GONE }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun newPage(id: Int) {
        val wv = WebView(this)
        wv.visibility = View.GONE
        wv.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            setSupportMultipleWindows(true)
            javaScriptCanOpenWindowsAutomatically = true
            useWideViewPort = true
            loadWithOverviewMode = true
            setSupportZoom(true)
            builtInZoomControls = true
            displayZoomControls = false
            allowFileAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            userAgentString = userAgentString.replace("; wv", "")
        }
        CookieManager.getInstance().setAcceptThirdPartyCookies(wv, false)
        wv.webViewClient = object : WebViewClient() {
            override fun onPageStarted(v: WebView, url: String?, f: Bitmap?) = toChrome("orbit.load($id,true,${q(url)})")
            override fun onPageFinished(v: WebView, url: String?) {
                toChrome("orbit.load($id,false,${q(url)})")
                v.evaluateJavascript(ICON_JS) { r -> if (r != null && r != "null") toChrome("orbit.meta($id,{icon:$r})") }
            }
            override fun shouldOverrideUrlLoading(v: WebView, req: WebResourceRequest): Boolean {
                val u = req.url
                return when (u.scheme) {
                    "http", "https", "about", "data", "blob", "javascript" -> false
                    else -> { try { startActivity(Intent(Intent.ACTION_VIEW, u)) } catch (e: Exception) { }; true }
                }
            }
        }
        wv.webChromeClient = object : WebChromeClient() {
            override fun onReceivedTitle(v: WebView, title: String?) = toChrome("orbit.meta($id,{title:${q(title)}})")
            // links that ask for a new window open as a new planet
            override fun onCreateWindow(view: WebView, isDialog: Boolean, isUserGesture: Boolean, resultMsg: Message): Boolean {
                val temp = WebView(this@MainActivity)
                temp.webViewClient = object : WebViewClient() {
                    private fun hand(url: String?) { if (!url.isNullOrEmpty() && url != "about:blank") { toChrome("orbit.open(${q(url)})"); temp.stopLoading(); temp.destroy() } }
                    override fun shouldOverrideUrlLoading(v: WebView, req: WebResourceRequest): Boolean { hand(req.url.toString()); return true }
                    override fun onPageStarted(v: WebView, url: String?, f: Bitmap?) = hand(url)
                }
                (resultMsg.obj as WebView.WebViewTransport).webView = temp
                resultMsg.sendToTarget()
                return true
            }
            override fun onShowFileChooser(w: WebView, cb: ValueCallback<Array<Uri>>, params: FileChooserParams): Boolean {
                fileCallback?.onReceiveValue(null)
                fileCallback = cb
                return try { startActivityForResult(params.createIntent(), FILE_REQ); true } catch (e: Exception) { fileCallback = null; false }
            }
        }
        wv.setDownloadListener { url, ua, cd, mime, _ ->
            try {
                val name = URLUtil.guessFileName(url, cd, mime)
                val req = DownloadManager.Request(Uri.parse(url)).apply {
                    setMimeType(mime); addRequestHeader("User-Agent", ua)
                    CookieManager.getInstance().getCookie(url)?.let { addRequestHeader("Cookie", it) }
                    setTitle(name)
                    setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                    setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name)
                }
                (getSystemService(DOWNLOAD_SERVICE) as DownloadManager).enqueue(req)
                toChrome("orbit.download(${q(name)},true)")
            } catch (e: Exception) { toChrome("orbit.download('file',false)") }
        }
        content.addView(wv, pageParams())
        pages[id] = wv
    }

    @Deprecated("kept for older Android versions")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == FILE_REQ) {
            fileCallback?.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(resultCode, data))
            fileCallback = null
        } else super.onActivityResult(requestCode, resultCode, data)
    }

    // ---------- messages from the UI ----------
    inner class Bridge {
        @JavascriptInterface
        fun post(msg: String) { runOnUiThread { handle(msg) } }
    }

    private fun handle(msg: String) {
        val v = try { JSONObject(msg) } catch (e: Exception) { return }
        val id = v.optInt("id", 0)
        val wv = pages[id]
        when (v.optString("t")) {
            "save" -> try { val j = v.optString("json"); JSONObject(j); stateFile.writeText(j) } catch (e: Exception) { }
            "finish" -> {
                val st = readState()
                val s = st.optJSONObject("S") ?: JSONObject().also { st.put("S", it) }
                v.optJSONObject("state")?.optJSONObject("S")?.let { p -> p.keys().forEach { k -> s.put(k, p.get(k)) } }
                stateFile.writeText(st.toString())
                loadChrome(false)
            }
            "welcome" -> loadChrome(true)
            "new" -> newPage(id)
            "nav" -> wv?.loadUrl(v.optString("url"))
            "close" -> wv?.let { content.removeView(it); it.destroy(); pages.remove(id) }
            "view" -> showPage(if (v.isNull("id")) null else v.optInt("id"))
            "back" -> if (wv != null) { if (wv.canGoBack()) wv.goBack() else toChrome("orbit.cantGoBack()") }
            "forward" -> if (wv?.canGoForward() == true) wv.goForward()
            "reload" -> wv?.reload()
            "layout" -> {
                val d = resources.displayMetrics.density
                topPx = (v.optDouble("top", 0.0) * d).toInt(); bottomPx = (v.optDouble("bottom", 0.0) * d).toInt()
                pages.values.forEach { it.layoutParams = pageParams() }
            }
            "theme" -> applyBars(v.optString("top", "#141A24"), v.optString("bottom", "#1D2533"), v.optBoolean("dark", true))
            "clear" -> {
                CookieManager.getInstance().removeAllCookies(null)
                WebStorage.getInstance().deleteAllData()
                pages.values.forEach { it.clearCache(true) }
            }
            "share" -> startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, v.optString("url")), null))
            "exit" -> moveTaskToBack(true)
        }
    }

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        if (welcomeMode) super.onBackPressed() else toChrome("window.orbit&&orbit.hwBack&&orbit.hwBack()")
    }

    override fun onPause() { super.onPause(); chrome.onPause(); pages.values.forEach { it.onPause() } }
    override fun onResume() { super.onResume(); chrome.onResume(); pages.values.forEach { it.onResume() } }
    override fun onDestroy() { clearPages(); chrome.destroy(); super.onDestroy() }

    companion object {
        private const val FILE_REQ = 7
        private const val ICON_JS = "(function(){var l=document.querySelector('link[rel~=icon]');return l?l.href:location.origin+'/favicon.ico'})()"
    }
}
