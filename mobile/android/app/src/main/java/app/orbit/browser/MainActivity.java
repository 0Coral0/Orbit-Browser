package app.orbit.browser;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.Bitmap;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.CookieManager;
import android.webkit.DownloadListener;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import androidx.webkit.JavaScriptReplyProxy;
import androidx.webkit.WebMessageCompat;
import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;

/** Orbit's desktop chrome, hosted in a WebView, with native WebViews for pages. */
public final class MainActivity extends Activity {
    private static final String ORIGIN = "https://orbit.local";
    private static final String PREFS = "orbit";
    private static final String STATE = "desktop.state";
    private static final int PICK_FILE = 4;
    private static final int NIGHT = 0xFF141A3A;

    private final Map<Integer, Page> pages = new HashMap<>();
    private final Map<WebView, Integer> pageIds = new HashMap<>();
    private WebView chrome;
    private FrameLayout contentHost;
    private Viewport viewport;
    private int activePage = -1;
    private ValueCallback<Uri[]> fileCallback;

    private static final class Page {
        final int id;
        final WebView webView;

        Page(int id, WebView webView) {
            this.id = id;
            this.webView = webView;
        }
    }

    private static final class Viewport {
        float x;
        float y;
        float width;
        float height;
        float innerWidth;
        float innerHeight;
    }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        CookieManager.getInstance().setAcceptCookie(true);
        buildChrome();
        loadChrome();
    }

    @Override protected void onDestroy() {
        for (Page page : pages.values()) page.webView.destroy();
        pages.clear();
        pageIds.clear();
        if (chrome != null) chrome.destroy();
        super.onDestroy();
    }

    private void buildChrome() {
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(NIGHT);

        chrome = new WebView(this);
        WebSettings settings = chrome.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setMediaPlaybackRequiresUserGesture(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        chrome.setBackgroundColor(NIGHT);
        chrome.addJavascriptInterface(new ChromeIpc(), "OrbitChromeIpc");
        if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            WebViewCompat.addWebMessageListener(chrome, "ipc", Collections.singleton("*"), this::onWebMessage);
        }
        chrome.addOnLayoutChangeListener((view, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom) -> layoutPages());
        root.addView(chrome, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        contentHost = new FrameLayout(this);
        root.addView(contentHost, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(root);
    }

    private void loadChrome() {
        String html;
        try {
            html = readAsset("index.html");
        } catch (Exception e) {
            throw new IllegalStateException("Could not load Orbit UI", e);
        }
        String saved = getSharedPreferences(PREFS, MODE_PRIVATE).getString(STATE, "{}");
        if (saved == null || saved.trim().isEmpty()) saved = "{}";
        String mobile = "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1, viewport-fit=cover\">"
            + "<style>"
            + "#winctl,.rz{display:none!important}"
            + "#tabs{overflow:hidden}"
            + "#orbit-tabs{display:flex;align-items:flex-end;gap:4px;flex:1;min-width:0;overflow-x:auto;scrollbar-width:none}"
            + "#orbit-tabs::-webkit-scrollbar{display:none}"
            + "@media (max-width:640px){:root{--tabw:132px}#bar{padding:0 8px;gap:4px}.nav{width:36px;height:36px}#addr{height:36px;border-radius:18px}.pwrap{grid-template-columns:1fr}.pnav{flex-direction:row;align-items:center;padding:10px 12px;gap:6px;overflow-x:auto}.pnav h2{display:none}.pnav .grow{display:none}.pbody{padding:18px 16px 48px}#solar{scale:.72}#home{gap:12px}.homelogo{width:120px;height:120px}.hello h1{font-size:25px}}"
            + "</style>"
            + "<script>window.__state = " + saved + ";</script>"
            + "<script>"
            + "if (!window.ipc || typeof window.ipc.postMessage !== 'function') window.ipc = { postMessage: function(message) { OrbitChromeIpc.postMessage(message); } };"
            + "(function(){function report(){var el=document.getElementById('view');if(!el||!window.ipc)return;var r=el.getBoundingClientRect();window.ipc.postMessage(JSON.stringify({t:'viewport',x:r.left,y:r.top,w:r.width,h:r.height,iw:window.innerWidth,ih:window.innerHeight}));}"
            + "function wrapTabs(){var strip=document.getElementById('tabs');if(!strip||document.getElementById('orbit-tabs'))return;var wrap=document.createElement('div');wrap.id='orbit-tabs';strip.insertBefore(wrap,strip.firstChild);function park(){Array.prototype.slice.call(strip.querySelectorAll(':scope > .tab')).forEach(function(el){wrap.appendChild(el);});}park();new MutationObserver(park).observe(strip,{childList:true});}"
            + "window.addEventListener('DOMContentLoaded',function(){wrapTabs();report();var el=document.getElementById('view');if(el&&window.ResizeObserver)new ResizeObserver(report).observe(el);});"
            + "window.addEventListener('resize',report);"
            + "})();"
            + "</script>";
        html = html.replace("<head>", "<head>" + mobile);
        chrome.loadDataWithBaseURL(ORIGIN + "/", html, "text/html", "UTF-8", null);
    }

    private String readAsset(String name) throws Exception {
        try (InputStream in = getAssets().open(name); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192];
            int count;
            while ((count = in.read(buffer)) != -1) out.write(buffer, 0, count);
            return new String(out.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    private void onWebMessage(WebView view, WebMessageCompat message, Uri sourceOrigin, boolean isMainFrame, JavaScriptReplyProxy replyProxy) {
        if (isMainFrame && message.getType() == WebMessageCompat.TYPE_STRING) handleUiMessage(message.getData());
    }

    private final class ChromeIpc {
        @android.webkit.JavascriptInterface
        public void postMessage(String message) {
            runOnUiThread(() -> handleUiMessage(message));
        }
    }

    private void handleUiMessage(String raw) {
        if (raw == null || raw.isEmpty()) return;
        try {
            JSONObject message = new JSONObject(raw);
            String type = message.optString("t");
            switch (type) {
                case "save":
                    getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                        .putString(STATE, message.optString("json", "{}"))
                        .apply();
                    break;
                case "new":
                    createPage(message.optInt("id"));
                    break;
                case "nav": {
                    Page page = pages.get(message.optInt("id"));
                    String url = message.optString("url");
                    if (page != null && (url.startsWith("http://") || url.startsWith("https://") || url.equals("about:blank"))) {
                        page.webView.loadUrl(url);
                    }
                    break;
                }
                case "close":
                    closePage(message.optInt("id"));
                    break;
                case "view":
                    activePage = message.isNull("id") ? -1 : message.optInt("id");
                    layoutPages();
                    break;
                case "back":
                    evaluatePage(message.optInt("id"), "history.back()");
                    break;
                case "forward":
                    evaluatePage(message.optInt("id"), "history.forward()");
                    break;
                case "reload":
                    evaluatePage(message.optInt("id"), "location.reload()");
                    break;
                case "viewport": {
                    Viewport next = new Viewport();
                    next.x = (float) message.optDouble("x");
                    next.y = (float) message.optDouble("y");
                    next.width = (float) message.optDouble("w");
                    next.height = (float) message.optDouble("h");
                    next.innerWidth = (float) message.optDouble("iw");
                    next.innerHeight = (float) message.optDouble("ih");
                    viewport = next;
                    layoutPages();
                    break;
                }
                default:
                    break;
            }
        } catch (Exception ignored) {
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private void createPage(int id) {
        if (id <= 0 || pages.containsKey(id)) return;
        WebView webView = new WebView(this);
        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setDatabaseEnabled(true);
        settings.setSupportMultipleWindows(false);
        settings.setJavaScriptCanOpenWindowsAutomatically(false);
        settings.setMediaPlaybackRequiresUserGesture(true);
        settings.setBuiltInZoomControls(true);
        settings.setDisplayZoomControls(false);
        settings.setLoadWithOverviewMode(true);
        settings.setUseWideViewPort(true);
        webView.setScrollBarStyle(View.SCROLLBARS_INSIDE_OVERLAY);
        webView.setBackgroundColor(0xFFFFFFFF);

        Page page = new Page(id, webView);
        pages.put(id, page);
        pageIds.put(webView, id);

        boolean modern = WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER);
        if (modern) {
            WebViewCompat.addWebMessageListener(webView, "ipc", Collections.singleton("*"), this::onPageMessage);
            if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
                WebViewCompat.addDocumentStartJavaScript(webView, PAGE_JS, Collections.singleton("*"));
            }
        } else {
            webView.addJavascriptInterface(new PageIpc(id), "ipc");
        }

        webView.setWebViewClient(new OrbitClient(page));
        webView.setWebChromeClient(new OrbitChrome(page));
        webView.setDownloadListener(downloadListener());
        webView.setVisibility(View.GONE);
        contentHost.addView(webView, new FrameLayout.LayoutParams(0, 0));
        layoutPages();
    }

    private void closePage(int id) {
        Page page = pages.remove(id);
        if (page == null) return;
        pageIds.remove(page.webView);
        contentHost.removeView(page.webView);
        page.webView.destroy();
        if (activePage == id) activePage = -1;
        layoutPages();
    }

    private void onPageMessage(WebView view, WebMessageCompat message, Uri sourceOrigin, boolean isMainFrame, JavaScriptReplyProxy replyProxy) {
        if (!isMainFrame || message.getType() != WebMessageCompat.TYPE_STRING) return;
        Integer id = pageIds.get(view);
        if (id == null) return;
        try {
            JSONObject event = new JSONObject(message.getData());
            if (!"meta".equals(event.optString("t"))) return;
            JSONObject meta = new JSONObject();
            if (event.has("title")) meta.put("title", event.optString("title"));
            if (event.has("icon")) meta.put("icon", event.optString("icon"));
            if (event.has("url")) meta.put("url", event.optString("url"));
            sendOrbitMeta(id, meta);
        } catch (Exception ignored) {
        }
    }

    private final class PageIpc {
        private final int id;
        PageIpc(int id) { this.id = id; }

        @android.webkit.JavascriptInterface
        public void postMessage(String message) {
            runOnUiThread(() -> {
                if (!pages.containsKey(id)) return;
                try {
                    JSONObject event = new JSONObject(message);
                    if (!"meta".equals(event.optString("t"))) return;
                    JSONObject meta = new JSONObject();
                    if (event.has("title")) meta.put("title", event.optString("title"));
                    if (event.has("icon")) meta.put("icon", event.optString("icon"));
                    if (event.has("url")) meta.put("url", event.optString("url"));
                    sendOrbitMeta(id, meta);
                } catch (Exception ignored) {
                }
            });
        }
    }

    private void sendOrbitMeta(int id, JSONObject meta) {
        chrome.evaluateJavascript("window.orbit && window.orbit.meta(" + id + "," + meta.toString() + ")", null);
    }

    private void evaluatePage(int id, String script) {
        Page page = pages.get(id);
        if (page != null) page.webView.evaluateJavascript(script, null);
    }

    private void layoutPages() {
        if (contentHost == null || viewport == null || viewport.innerWidth <= 0 || viewport.innerHeight <= 0) return;
        float scaleX = chrome.getWidth() / viewport.innerWidth;
        float scaleY = chrome.getHeight() / viewport.innerHeight;
        if (scaleX <= 0 || scaleY <= 0) return;
        int x = Math.round(viewport.x * scaleX);
        int y = Math.round(viewport.y * scaleY);
        int width = Math.round(viewport.width * scaleX);
        int height = Math.round(viewport.height * scaleY);
        for (Page page : pages.values()) {
            boolean visible = page.id == activePage;
            page.webView.setVisibility(visible ? View.VISIBLE : View.GONE);
            FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(Math.max(1, width), Math.max(1, height));
            params.leftMargin = x;
            params.topMargin = y;
            page.webView.setLayoutParams(params);
        }
    }

    private final class OrbitClient extends WebViewClient {
        private final Page page;
        OrbitClient(Page page) { this.page = page; }

        @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
            Uri uri = request.getUrl();
            String scheme = uri.getScheme() == null ? "" : uri.getScheme().toLowerCase(Locale.ROOT);
            if (scheme.equals("http") || scheme.equals("https")) return false;
            try { startActivity(new Intent(Intent.ACTION_VIEW, uri)); }
            catch (ActivityNotFoundException ignored) { }
            return true;
        }

        @Override public void onPageStarted(WebView view, String url, Bitmap favicon) {
            sendLoad(page.id, true, url);
        }

        @Override public void onPageFinished(WebView view, String url) {
            sendLoad(page.id, false, view.getUrl() == null ? url : view.getUrl());
            view.evaluateJavascript(PAGE_META_JS, null);
        }

        @Override public void doUpdateVisitedHistory(WebView view, String url, boolean isReload) {
            view.evaluateJavascript(PAGE_META_JS, null);
        }
    }

    private final class OrbitChrome extends WebChromeClient {
        private final Page page;
        OrbitChrome(Page page) { this.page = page; }

        @Override public void onReceivedTitle(WebView view, String title) {
            if (title == null || title.trim().isEmpty()) return;
            try {
                JSONObject meta = new JSONObject().put("title", title.trim());
                sendOrbitMeta(page.id, meta);
            } catch (Exception ignored) {
            }
        }

        @Override public boolean onShowFileChooser(WebView webView, ValueCallback<Uri[]> callback, FileChooserParams params) {
            if (fileCallback != null) fileCallback.onReceiveValue(null);
            fileCallback = callback;
            Intent intent = params.createIntent();
            try { startActivityForResult(intent, PICK_FILE); return true; }
            catch (ActivityNotFoundException e) { fileCallback = null; return false; }
        }
    }

    private void sendLoad(int id, boolean started, String url) {
        chrome.evaluateJavascript(
            "window.orbit && window.orbit.load(" + id + "," + started + "," + jsonString(url == null ? "" : url) + ")",
            null
        );
    }

    private String jsonString(String value) {
        try {
            String encoded = new JSONArray().put(value).toString();
            return encoded.substring(1, encoded.length() - 1);
        } catch (Exception e) {
            return "\"\"";
        }
    }

    @Override public void onBackPressed() {
        Page page = pages.get(activePage);
        if (page != null && page.webView.canGoBack()) page.webView.goBack();
        else super.onBackPressed();
    }

    private DownloadListener downloadListener() {
        return (url, userAgent, contentDisposition, mimeType, contentLength) -> {
            try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url))); }
            catch (ActivityNotFoundException ignored) { }
        };
    }

    @Override protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != PICK_FILE || fileCallback == null) return;
        Uri[] result = resultCode == RESULT_OK ? WebChromeClient.FileChooserParams.parseResult(resultCode, data) : null;
        fileCallback.onReceiveValue(result);
        fileCallback = null;
    }

    private static final String PAGE_JS = "(() => {"
        + "if (window.__orbit) return; window.__orbit = 1;"
        + "const post = (o) => { try { window.ipc.postMessage(JSON.stringify(o)); } catch (e) {} };"
        + "const icon = () => { const l = document.querySelector('link[rel~=\"icon\"]'); return l ? l.href : location.origin + '/favicon.ico'; };"
        + "const meta = () => post({ t: 'meta', url: location.href, icon: icon() });"
        + "addEventListener('DOMContentLoaded', meta);"
        + "addEventListener('load', meta);"
        + "addEventListener('popstate', () => post({ t: 'meta', url: location.href }));"
        + "for (const m of ['pushState', 'replaceState']) {"
        + "const orig = history[m];"
        + "history[m] = function () { const r = orig.apply(this, arguments); post({ t: 'meta', url: location.href }); return r; };"
        + "}"
        + "})();";

    private static final String PAGE_META_JS = "(function(){var l=document.querySelector('link[rel~=\"icon\"]');var icon=l?l.href:location.origin+'/favicon.ico';window.ipc.postMessage(JSON.stringify({t:'meta',url:location.href,icon:icon}));})()";
}
