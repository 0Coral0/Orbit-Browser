package app.orbit.browser;

import android.webkit.WebView;

final class BrowserTab {
    final WebView webView;
    final boolean temporary;
    String title = "New tab";
    String url = "";

    BrowserTab(WebView webView, boolean temporary) {
        this.webView = webView;
        this.temporary = temporary;
    }
}
