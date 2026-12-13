package app.orbit.browser;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.os.Message;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.webkit.CookieManager;
import android.webkit.DownloadListener;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.EditText;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.PopupMenu;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;

import java.io.UnsupportedEncodingException;
import java.net.URLEncoder;
import java.util.ArrayList;
import java.util.Locale;

/** A dependency-free Android browser shell. All browser state is stored locally. */
public final class MainActivity extends Activity {
    private static final String HOME = "https://www.google.com";
    private static final String PREFS = "orbit";
    private static final String SESSION = "session";
    private static final int PICK_FILE = 4;
    private static final int INK = Color.rgb(232, 235, 255);
    private static final int NIGHT = Color.rgb(20, 26, 58);
    private static final int PANEL = Color.rgb(31, 39, 79);

    private final ArrayList<BrowserTab> tabs = new ArrayList<>();
    private final ArrayList<String> bookmarks = new ArrayList<>();
    private LinearLayout tabBar;
    private ViewGroup pageHost;
    private EditText omnibox;
    private ProgressBar progress;
    private Button back;
    private Button forward;
    private Button reload;
    private int selected = -1;
    private ValueCallback<Uri[]> fileCallback;

    private static final class BrowserTab {
        final WebView webView;
        final boolean temporary;
        String title = "New tab";

        BrowserTab(WebView webView, boolean temporary) {
            this.webView = webView;
            this.temporary = temporary;
        }
    }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        CookieManager.getInstance().setAcceptCookie(true);
        buildChrome();
        restoreBookmarks();
        if (!restoreSession()) addTab(HOME, false, true);
    }

    @Override protected void onPause() {
        saveSession();
        super.onPause();
    }

    @Override protected void onDestroy() {
        for (BrowserTab tab : tabs) tab.webView.destroy();
        super.onDestroy();
    }

    private void buildChrome() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(NIGHT);

        LinearLayout controls = row();
        back = control("‹", "Back", v -> active().goBack());
        forward = control("›", "Forward", v -> active().goForward());
        reload = control("↻", "Reload", v -> active().reload());
        Button menu = control("⋮", "More", this::showMenu);
        omnibox = new EditText(this);
        omnibox.setSingleLine(true);
        omnibox.setTextColor(INK);
        omnibox.setTextSize(16);
        omnibox.setHintTextColor(Color.rgb(166, 177, 224));
        omnibox.setHint("Search or enter address");
        omnibox.setBackgroundColor(PANEL);
        omnibox.setPadding(dp(14), 0, dp(14), 0);
        omnibox.setImeOptions(EditorInfo.IME_ACTION_GO);
        omnibox.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_URI);
        omnibox.setOnEditorActionListener((v, action, event) -> {
            if (action == EditorInfo.IME_ACTION_GO || (event != null && event.getKeyCode() == KeyEvent.KEYCODE_ENTER)) {
                navigate(omnibox.getText().toString()); return true;
            }
            return false;
        });
        controls.addView(back);
        controls.addView(forward);
        controls.addView(reload);
        controls.addView(omnibox, new LinearLayout.LayoutParams(0, dp(48), 1));
        controls.addView(menu);
        root.addView(controls);

        progress = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        progress.setMax(100);
        progress.setVisibility(View.GONE);
        root.addView(progress, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(3)));

        HorizontalScrollView tabScroll = new HorizontalScrollView(this);
        tabScroll.setHorizontalScrollBarEnabled(false);
        tabBar = row();
        tabScroll.addView(tabBar);
        root.addView(tabScroll, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(42)));

        pageHost = new android.widget.FrameLayout(this);
        root.addView(pageHost, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1));

        LinearLayout bottom = row();
        bottom.setGravity(Gravity.CENTER);
        bottom.addView(wideButton("+ New", v -> addTab(HOME, false, true)), new LinearLayout.LayoutParams(0, dp(48), 1));
        bottom.addView(wideButton("◌ Temp", v -> addTab(HOME, true, true)), new LinearLayout.LayoutParams(0, dp(48), 1));
        bottom.addView(wideButton("⌕ Find", v -> findInPage()), new LinearLayout.LayoutParams(0, dp(48), 1));
        root.addView(bottom);
        setContentView(root);
    }

    @SuppressLint("SetJavaScriptEnabled")
    private void addTab(String address, boolean temporary, boolean select) {
        WebView view = new WebView(this);
        WebSettings settings = view.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setDatabaseEnabled(true);
        settings.setSupportMultipleWindows(true);
        settings.setJavaScriptCanOpenWindowsAutomatically(true);
        settings.setMediaPlaybackRequiresUserGesture(true);
        settings.setBuiltInZoomControls(true);
        settings.setDisplayZoomControls(false);
        settings.setLoadWithOverviewMode(true);
        settings.setUseWideViewPort(true);
        if (temporary) {
            settings.setCacheMode(WebSettings.LOAD_NO_CACHE);
            settings.setSaveFormData(false);
        }
        view.setBackgroundColor(Color.WHITE);
        BrowserTab tab = new BrowserTab(view, temporary);
        view.setWebViewClient(new OrbitClient(tab));
        view.setWebChromeClient(new OrbitChrome(tab));
        view.setDownloadListener(downloadListener());
        tabs.add(tab);
        pageHost.addView(view, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        view.loadUrl(normalize(address));
        if (select) selectTab(tabs.size() - 1);
        renderTabs();
    }

    private final class OrbitClient extends WebViewClient {
        private final BrowserTab tab;
        OrbitClient(BrowserTab tab) { this.tab = tab; }

        @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
            Uri uri = request.getUrl();
            String scheme = uri.getScheme() == null ? "" : uri.getScheme().toLowerCase(Locale.ROOT);
            if (scheme.equals("http") || scheme.equals("https")) return false;
            try { startActivity(new Intent(Intent.ACTION_VIEW, uri)); }
            catch (ActivityNotFoundException ignored) { Toast.makeText(MainActivity.this, "No app can open this link", Toast.LENGTH_SHORT).show(); }
            return true;
        }

        @Override public void onPageFinished(WebView view, String url) {
            if (tab == current()) {
                omnibox.setText(url);
                updateControls();
            }
            saveSession();
        }
    }

    private final class OrbitChrome extends WebChromeClient {
        private final BrowserTab tab;
        OrbitChrome(BrowserTab tab) { this.tab = tab; }

        @Override public void onReceivedTitle(WebView view, String title) {
            tab.title = title == null || title.trim().isEmpty() ? "New tab" : title.trim();
            renderTabs();
        }

        @Override public void onProgressChanged(WebView view, int value) {
            if (tab != current()) return;
            progress.setProgress(value);
            progress.setVisibility(value >= 100 ? View.GONE : View.VISIBLE);
        }

        @Override public boolean onCreateWindow(WebView view, boolean dialog, boolean userGesture, Message resultMsg) {
            addTab(HOME, false, true);
            WebView.WebViewTransport transport = (WebView.WebViewTransport) resultMsg.obj;
            transport.setWebView(active());
            resultMsg.sendToTarget();
            return true;
        }

        @Override public boolean onShowFileChooser(WebView webView, ValueCallback<Uri[]> callback, FileChooserParams params) {
            if (fileCallback != null) fileCallback.onReceiveValue(null);
            fileCallback = callback;
            Intent intent = params.createIntent();
            try { startActivityForResult(intent, PICK_FILE); return true; }
            catch (ActivityNotFoundException e) { fileCallback = null; return false; }
        }
    }

    private DownloadListener downloadListener() {
        return (url, userAgent, contentDisposition, mimeType, contentLength) -> {
            try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url))); }
            catch (ActivityNotFoundException ignored) { Toast.makeText(this, "Download link copied to the browser", Toast.LENGTH_SHORT).show(); }
        };
    }

    @Override protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != PICK_FILE || fileCallback == null) return;
        Uri[] result = resultCode == RESULT_OK ? WebChromeClient.FileChooserParams.parseResult(resultCode, data) : null;
        fileCallback.onReceiveValue(result);
        fileCallback = null;
    }

    private void navigate(String raw) {
        if (selected < 0) addTab(raw, false, true);
        else active().loadUrl(normalize(raw));
    }

    private String normalize(String raw) {
        String value = raw == null ? "" : raw.trim();
        if (value.isEmpty()) return HOME;
        String lowered = value.toLowerCase(Locale.ROOT);
        if (lowered.startsWith("http://") || lowered.startsWith("https://")) return value;
        if (value.contains(".") && !value.contains(" ")) return "https://" + value;
        try {
            return "https://www.google.com/search?q=" + URLEncoder.encode(value, "UTF-8");
        } catch (UnsupportedEncodingException impossible) {
            return "https://www.google.com/search?q=" + value;
        }
    }

    private void selectTab(int index) {
        if (index < 0 || index >= tabs.size()) return;
        selected = index;
        for (int i = 0; i < tabs.size(); i++) tabs.get(i).webView.setVisibility(i == selected ? View.VISIBLE : View.GONE);
        BrowserTab tab = current();
        omnibox.setText(tab.webView.getUrl() == null ? "" : tab.webView.getUrl());
        updateControls();
        renderTabs();
        tab.webView.requestFocus();
    }

    private void closeTab(int index) {
        if (index < 0 || index >= tabs.size()) return;
        BrowserTab tab = tabs.remove(index);
        pageHost.removeView(tab.webView);
        if (tab.temporary) tab.webView.clearCache(true);
        tab.webView.destroy();
        if (tabs.isEmpty()) { selected = -1; addTab(HOME, false, true); }
        else selectTab(Math.max(0, Math.min(index, tabs.size() - 1)));
        saveSession();
    }

    private void renderTabs() {
        if (tabBar == null) return;
        tabBar.removeAllViews();
        for (int i = 0; i < tabs.size(); i++) {
            final int index = i;
            BrowserTab tab = tabs.get(i);
            Button button = new Button(this);
            String title = tab.temporary ? "◌ " + tab.title : tab.title;
            button.setText(getString(R.string.tab_title, ellipsize(title, 18)));
            button.setTextColor(INK);
            button.setTextSize(13);
            button.setAllCaps(false);
            button.setBackgroundColor(index == selected ? Color.rgb(69, 82, 144) : PANEL);
            button.setOnClickListener(v -> selectTab(index));
            button.setOnLongClickListener(v -> { closeTab(index); return true; });
            tabBar.addView(button, new LinearLayout.LayoutParams(dp(150), dp(42)));
        }
    }

    private void updateControls() {
        if (selected < 0) return;
        back.setEnabled(active().canGoBack());
        forward.setEnabled(active().canGoForward());
    }

    private void showMenu(View anchor) {
        PopupMenu menu = new PopupMenu(this, anchor);
        menu.getMenu().add("Bookmark this page");
        menu.getMenu().add("Bookmarks");
        menu.getMenu().add("Share page");
        menu.getMenu().add("Desktop site");
        menu.getMenu().add("Clear browsing data");
        menu.setOnMenuItemClickListener(item -> {
            switch (item.getTitle().toString()) {
                case "Bookmark this page": addBookmark(); break;
                case "Bookmarks": showBookmarks(); break;
                case "Share page": sharePage(); break;
                case "Desktop site": toggleDesktopSite(); break;
                case "Clear browsing data": clearData(); break;
            }
            return true;
        });
        menu.show();
    }

    private void addBookmark() {
        String url = active().getUrl();
        if (url == null || bookmarks.contains(url)) return;
        bookmarks.add(url);
        persistBookmarks();
        Toast.makeText(this, "Bookmark saved", Toast.LENGTH_SHORT).show();
    }

    private void showBookmarks() {
        final String[] values = bookmarks.isEmpty() ? new String[]{"No bookmarks yet"} : bookmarks.toArray(new String[0]);
        new android.app.AlertDialog.Builder(this).setTitle("Bookmarks")
            .setItems(values, (dialog, which) -> { if (!bookmarks.isEmpty()) navigate(bookmarks.get(which)); })
            .setNegativeButton("Close", null).show();
    }

    private void sharePage() {
        Intent send = new Intent(Intent.ACTION_SEND);
        send.setType("text/plain");
        send.putExtra(Intent.EXTRA_TEXT, active().getUrl());
        startActivity(Intent.createChooser(send, "Share page"));
    }

    private void toggleDesktopSite() {
        WebSettings s = active().getSettings();
        String ua = s.getUserAgentString();
        boolean desktop = ua != null && ua.contains("OrbitDesktop");
        s.setUserAgentString(desktop ? null : (ua == null ? "Mozilla/5.0" : ua) + " OrbitDesktop");
        active().reload();
    }

    private void clearData() {
        for (BrowserTab tab : tabs) tab.webView.clearHistory();
        CookieManager.getInstance().removeAllCookies(null);
        CookieManager.getInstance().flush();
        for (BrowserTab tab : tabs) tab.webView.clearCache(true);
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().remove(SESSION).apply();
        Toast.makeText(this, "Browsing data cleared", Toast.LENGTH_SHORT).show();
    }

    private void findInPage() {
        final EditText input = new EditText(this);
        input.setHint("Find on page");
        new android.app.AlertDialog.Builder(this).setTitle("Find in page").setView(input)
            .setPositiveButton("Find", (dialog, which) -> active().findAllAsync(input.getText().toString()))
            .setNegativeButton("Close", (dialog, which) -> active().clearMatches()).show();
    }

    private boolean restoreSession() {
        String raw = getSharedPreferences(PREFS, MODE_PRIVATE).getString(SESSION, "");
        try {
            JSONArray array = new JSONArray(raw);
            for (int i = 0; i < array.length(); i++) addTab(array.getString(i), false, false);
            if (tabs.isEmpty()) return false;
            selectTab(0);
            return true;
        } catch (Exception ignored) { return false; }
    }

    private void saveSession() {
        JSONArray values = new JSONArray();
        for (BrowserTab tab : tabs) if (!tab.temporary && tab.webView.getUrl() != null) values.put(tab.webView.getUrl());
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(SESSION, values.toString()).apply();
    }

    private void restoreBookmarks() {
        String raw = getSharedPreferences(PREFS, MODE_PRIVATE).getString("bookmarks", "[]");
        try { JSONArray array = new JSONArray(raw); for (int i = 0; i < array.length(); i++) bookmarks.add(array.getString(i)); }
        catch (Exception ignored) { }
    }

    private void persistBookmarks() {
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString("bookmarks", new JSONArray(bookmarks).toString()).apply();
    }

    @Override public void onBackPressed() {
        if (selected >= 0 && active().canGoBack()) active().goBack(); else super.onBackPressed();
    }

    private WebView active() { return current().webView; }
    private BrowserTab current() { return tabs.get(selected); }
    private LinearLayout row() { LinearLayout row = new LinearLayout(this); row.setOrientation(LinearLayout.HORIZONTAL); row.setBackgroundColor(NIGHT); return row; }
    private Button control(String text, String description, View.OnClickListener listener) { Button b = wideButton(text, listener); b.setContentDescription(description); return b; }
    private Button wideButton(String text, View.OnClickListener listener) { Button b = new Button(this); b.setText(text); b.setTextColor(INK); b.setAllCaps(false); b.setTextSize(15); b.setBackgroundColor(PANEL); b.setOnClickListener(listener); return b; }
    private int dp(int value) { return Math.round(value * getResources().getDisplayMetrics().density); }
    private String ellipsize(String value, int limit) { return value.length() <= limit ? value : value.substring(0, limit - 1) + "…"; }
}
