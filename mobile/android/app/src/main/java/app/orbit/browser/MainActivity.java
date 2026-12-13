package app.orbit.browser;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.text.InputType;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.webkit.CookieManager;
import android.webkit.DownloadListener;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.EditText;
import android.widget.FrameLayout;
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

/** A mobile-first Orbit browser shell with native tabs and an Orbit homepage. */
public final class MainActivity extends Activity {
    private static final String PREFS = "orbit";
    private static final String SESSION = "session";
    private static final String BOOKMARKS = "bookmarks";
    private static final int PICK_FILE = 4;

    private static final int INK = 0xFF141A3A;
    private static final int DUSK = 0xFF232B5C;
    private static final int LIFT = 0xFF303A78;
    private static final int MIST = 0xFFE8EBFF;
    private static final int DIM = 0xFF9AA3D6;
    private static final int SUN = 0xFFFFB347;
    private static final int RING = 0xFF7C8CFF;

    private final ArrayList<BrowserTab> tabs = new ArrayList<>();
    private final ArrayList<String> bookmarks = new ArrayList<>();
    private LinearLayout tabStrip;
    private FrameLayout pageHost;
    private OrbitHomeView homeView;
    private EditText omnibox;
    private ProgressBar progress;
    private TextView back;
    private TextView forward;
    private TextView reload;
    private int selected = -1;
    private ValueCallback<Uri[]> fileCallback;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        CookieManager.getInstance().setAcceptCookie(true);
        buildChrome();
        restoreBookmarks();
        if (!restoreSession()) addTab("", false, true);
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
        GradientDrawable background = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{0xFF1D2550, 0xFF10163A});
        root.setBackground(background);
        root.setOnApplyWindowInsetsListener((view, insets) -> {
            view.setPadding(0, insets.getSystemWindowInsetTop(), 0, insets.getSystemWindowInsetBottom());
            return insets;
        });

        LinearLayout top = new LinearLayout(this);
        top.setOrientation(LinearLayout.HORIZONTAL);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(dp(8), dp(6), dp(8), dp(6));
        top.setBackgroundColor(DUSK);

        HorizontalScrollView scroll = new HorizontalScrollView(this);
        scroll.setHorizontalScrollBarEnabled(false);
        tabStrip = new LinearLayout(this);
        tabStrip.setOrientation(LinearLayout.HORIZONTAL);
        tabStrip.setGravity(Gravity.CENTER_VERTICAL);
        scroll.addView(tabStrip);
        LinearLayout.LayoutParams scrollParams = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        top.addView(scroll, scrollParams);

        TextView add = iconButton("+", "New tab", v -> addTab("", false, true));
        LinearLayout.LayoutParams addParams = new LinearLayout.LayoutParams(dp(40), dp(40));
        addParams.leftMargin = dp(6);
        top.addView(add, addParams);
        root.addView(top, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(52)));

        pageHost = new FrameLayout(this);
        homeView = new OrbitHomeView(this, new OrbitHomeView.Listener() {
            @Override public void onSearch(String text) { navigate(text); }
            @Override public void onPick(String url) { navigate(url); }
        });
        pageHost.addView(homeView, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        LinearLayout.LayoutParams pageParams = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1);
        root.addView(pageHost, pageParams);

        progress = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        progress.setMax(100);
        progress.setProgressTintList(ColorStateList.valueOf(SUN));
        progress.setVisibility(View.GONE);
        root.addView(progress, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(3)));

        LinearLayout bottom = new LinearLayout(this);
        bottom.setOrientation(LinearLayout.HORIZONTAL);
        bottom.setGravity(Gravity.CENTER_VERTICAL);
        bottom.setPadding(dp(8), dp(8), dp(8), dp(8));
        bottom.setBackgroundColor(DUSK);

        back = iconButton("‹", "Back", v -> { if (current() != null && active().canGoBack()) active().goBack(); });
        forward = iconButton("›", "Forward", v -> { if (current() != null && active().canGoForward()) active().goForward(); });
        reload = iconButton("⟳", "Reload", v -> { if (current() != null) active().reload(); });
        bottom.addView(back, iconParams());
        bottom.addView(forward, iconParams());
        bottom.addView(reload, iconParams());

        omnibox = new EditText(this);
        omnibox.setSingleLine(true);
        omnibox.setTextColor(MIST);
        omnibox.setHintTextColor(DIM);
        omnibox.setHint("Search or enter address");
        omnibox.setTextSize(15);
        omnibox.setImeOptions(EditorInfo.IME_ACTION_GO);
        omnibox.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI);
        GradientDrawable omniboxBg = new GradientDrawable();
        omniboxBg.setColor(INK);
        omniboxBg.setCornerRadius(dp(20));
        omniboxBg.setStroke(dp(1), LIFT);
        omnibox.setBackground(omniboxBg);
        omnibox.setPadding(dp(16), 0, dp(16), 0);
        omnibox.setOnEditorActionListener((v, action, event) -> {
            if (action == EditorInfo.IME_ACTION_GO || (event != null && event.getKeyCode() == KeyEvent.KEYCODE_ENTER)) {
                navigate(omnibox.getText().toString());
                omnibox.clearFocus();
                return true;
            }
            return false;
        });
        LinearLayout.LayoutParams omniParams = new LinearLayout.LayoutParams(0, dp(44), 1);
        omniParams.leftMargin = dp(8);
        omniParams.rightMargin = dp(8);
        bottom.addView(omnibox, omniParams);

        TextView menu = iconButton("⚙", "More", this::showMenu);
        bottom.addView(menu, iconParams());
        root.addView(bottom, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(64)));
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
        if (address != null && !address.isEmpty()) {
            tab.url = normalize(address);
            view.loadUrl(tab.url);
        }
        view.setWebViewClient(new OrbitClient(tab));
        view.setWebChromeClient(new OrbitChrome(tab));
        view.setDownloadListener(downloadListener());
        tabs.add(tab);
        pageHost.addView(view, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        if (select) selectTab(tabs.size() - 1);
        else renderTabs();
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
                tab.url = view.getUrl() == null ? url : view.getUrl();
                omnibox.setText(tab.url);
                updateControls();
            }
            saveSession();
            renderTabs();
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

        @Override public boolean onCreateWindow(WebView view, boolean dialog, boolean userGesture, android.os.Message resultMsg) {
            addTab("", false, true);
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
            catch (ActivityNotFoundException ignored) { Toast.makeText(this, "Download link opened", Toast.LENGTH_SHORT).show(); }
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
        String url = normalize(raw);
        if (selected < 0) {
            addTab(url, false, true);
            return;
        }
        BrowserTab tab = current();
        tab.url = url;
        if (url.isEmpty()) {
            tab.webView.stopLoading();
            selectTab(selected);
        } else {
            tab.webView.loadUrl(url);
        }
        omnibox.setText(url);
    }

    private String normalize(String raw) {
        String value = raw == null ? "" : raw.trim();
        if (value.isEmpty()) return "";
        String lowered = value.toLowerCase(Locale.ROOT);
        if (lowered.startsWith("http://") || lowered.startsWith("https://")) return value;
        if (value.contains(".") && !value.contains(" ")) return "https://" + value;
        try {
            return "https://duckduckgo.com/?q=" + URLEncoder.encode(value, "UTF-8");
        } catch (UnsupportedEncodingException impossible) {
            return "https://duckduckgo.com/?q=" + value;
        }
    }

    private void selectTab(int index) {
        if (index < 0 || index >= tabs.size()) return;
        selected = index;
        BrowserTab tab = current();
        for (int i = 0; i < tabs.size(); i++) {
            BrowserTab item = tabs.get(i);
            boolean showPage = i == selected && !item.url.isEmpty();
            item.webView.setVisibility(showPage ? View.VISIBLE : View.GONE);
        }
        homeView.setVisibility(tab.url.isEmpty() ? View.VISIBLE : View.GONE);
        omnibox.setText(tab.url);
        updateControls();
        renderTabs();
        homeView.refresh();
        if (!tab.url.isEmpty()) tab.webView.requestFocus();
    }

    private void closeTab(int index) {
        if (index < 0 || index >= tabs.size()) return;
        BrowserTab tab = tabs.remove(index);
        pageHost.removeView(tab.webView);
        if (tab.temporary) tab.webView.clearCache(true);
        tab.webView.destroy();
        if (tabs.isEmpty()) { selected = -1; addTab("", false, true); }
        else selectTab(Math.max(0, Math.min(index, tabs.size() - 1)));
        saveSession();
    }

    private void renderTabs() {
        if (tabStrip == null) return;
        tabStrip.removeAllViews();
        for (int i = 0; i < tabs.size(); i++) {
            final int index = i;
            BrowserTab tab = tabs.get(i);
            LinearLayout pill = new LinearLayout(this);
            pill.setOrientation(LinearLayout.HORIZONTAL);
            pill.setGravity(Gravity.CENTER_VERTICAL);
            pill.setPadding(dp(10), dp(6), dp(8), dp(6));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(dp(14));
            bg.setColor(index == selected ? LIFT : 0x33FFFFFF);
            if (index == selected) bg.setStroke(dp(1), RING);
            pill.setBackground(bg);

            TextView title = new TextView(this);
            title.setText((tab.temporary ? "◌ " : "") + ellipsize(tab.title, 16));
            title.setTextColor(index == selected ? MIST : DIM);
            title.setTextSize(13);
            title.setMaxWidth(dp(130));
            title.setEllipsize(TextUtils.TruncateAt.END);
            title.setSingleLine(true);
            pill.addView(title);

            TextView close = new TextView(this);
            close.setText("×");
            close.setTextColor(DIM);
            close.setTextSize(15);
            close.setGravity(Gravity.CENTER);
            close.setPadding(dp(6), 0, dp(2), 0);
            close.setOnClickListener(v -> closeTab(index));
            pill.addView(close);

            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            params.rightMargin = dp(6);
            pill.setOnClickListener(v -> selectTab(index));
            tabStrip.addView(pill, params);
        }
    }

    private void updateControls() {
        if (selected < 0 || current() == null) {
            back.setAlpha(.4f); forward.setAlpha(.4f); reload.setAlpha(.4f);
            return;
        }
        back.setAlpha(active().canGoBack() ? 1f : .4f);
        forward.setAlpha(active().canGoForward() ? 1f : .4f);
        reload.setAlpha(1f);
    }

    private void showMenu(View anchor) {
        PopupMenu menu = new PopupMenu(this, anchor);
        menu.getMenu().add("New tab");
        menu.getMenu().add("New private tab");
        menu.getMenu().add("Bookmark this page");
        menu.getMenu().add("Bookmarks");
        menu.getMenu().add("Share page");
        menu.getMenu().add("Desktop site");
        menu.getMenu().add("Find in page");
        menu.getMenu().add("Clear browsing data");
        menu.setOnMenuItemClickListener(item -> {
            switch (item.getTitle().toString()) {
                case "New tab": addTab("", false, true); break;
                case "New private tab": addTab("", true, true); break;
                case "Bookmark this page": addBookmark(); break;
                case "Bookmarks": showBookmarks(); break;
                case "Share page": sharePage(); break;
                case "Desktop site": toggleDesktopSite(); break;
                case "Find in page": findInPage(); break;
                case "Clear browsing data": clearData(); break;
            }
            return true;
        });
        menu.show();
    }

    private void addBookmark() {
        String url = current() == null ? null : active().getUrl();
        if (url == null || url.isEmpty() || bookmarks.contains(url)) return;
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
        String url = active().getUrl();
        if (url == null) return;
        Intent send = new Intent(Intent.ACTION_SEND);
        send.setType("text/plain");
        send.putExtra(Intent.EXTRA_TEXT, url);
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
        for (BrowserTab tab : tabs) if (!tab.temporary && tab.url != null && !tab.url.isEmpty()) values.put(tab.url);
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(SESSION, values.toString()).apply();
    }

    private void restoreBookmarks() {
        String raw = getSharedPreferences(PREFS, MODE_PRIVATE).getString(BOOKMARKS, "[]");
        try { JSONArray array = new JSONArray(raw); for (int i = 0; i < array.length(); i++) bookmarks.add(array.getString(i)); }
        catch (Exception ignored) { }
    }

    private void persistBookmarks() {
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(BOOKMARKS, new JSONArray(bookmarks).toString()).apply();
    }

    @Override public void onBackPressed() {
        if (current() != null && active().canGoBack()) active().goBack();
        else super.onBackPressed();
    }

    private WebView active() { return current().webView; }
    private BrowserTab current() { return selected >= 0 && selected < tabs.size() ? tabs.get(selected) : null; }
    private TextView iconButton(String text, String description, View.OnClickListener listener) {
        TextView button = new TextView(this);
        button.setText(text);
        button.setTextColor(MIST);
        button.setTextSize(20);
        button.setGravity(Gravity.CENTER);
        button.setTypeface(null, Typeface.BOLD);
        GradientDrawable bg = new GradientDrawable();
        bg.setShape(GradientDrawable.OVAL);
        bg.setColor(LIFT);
        button.setBackground(bg);
        button.setContentDescription(description);
        button.setOnClickListener(listener);
        return button;
    }
    private LinearLayout.LayoutParams iconParams() {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(dp(40), dp(40));
        params.rightMargin = dp(6);
        return params;
    }
    private int dp(int value) { return Math.round(value * getResources().getDisplayMetrics().density); }
    private String ellipsize(String value, int limit) { return value.length() <= limit ? value : value.substring(0, limit - 1) + "…"; }
}
