package app.orbit.browser;

import android.content.Context;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.GridLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.DateFormat;
import java.util.Date;
import java.util.Locale;

/** Orbit's mobile homepage: logo, greeting, search, and shortcut tiles. */
final class OrbitHomeView extends LinearLayout {
    private static final int MIST = 0xFFE8EBFF;
    private static final int DIM = 0xFF9AA3D6;
    private static final int INK = 0xFF141A3A;
    private static final int LIFT = 0xFF303A78;
    private static final int RING = 0xFF7C8CFF;
    private static final int SUN = 0xFFFFB347;

    interface Listener {
        void onSearch(String text);
        void onPick(String url);
    }

    private final Listener listener;
    private final TextView greeting;
    private final TextView date;

    private static final String[][] PICKS = {
        {"YouTube", "https://www.youtube.com"},
        {"Twitch", "https://www.twitch.tv"},
        {"Roblox", "https://www.roblox.com"},
        {"Reddit", "https://www.reddit.com"},
        {"Wikipedia", "https://www.wikipedia.org"},
        {"GitHub", "https://github.com"},
        {"Spotify", "https://open.spotify.com"},
        {"Weather", "https://weather.com"}
    };

    OrbitHomeView(Context context, Listener listener) {
        super(context);
        this.listener = listener;
        setOrientation(VERTICAL);
        setGravity(Gravity.CENTER);
        int pad = dp(28);
        setPadding(pad, dp(24), pad, dp(24));

        OrbitLogoView logo = new OrbitLogoView(context);
        LinearLayout.LayoutParams logoParams = new LinearLayout.LayoutParams(dp(128), dp(128));
        logoParams.bottomMargin = dp(-8);
        addView(logo, logoParams);

        greeting = new TextView(context);
        greeting.setTextColor(MIST);
        greeting.setTextSize(26);
        greeting.setTypeface(null, android.graphics.Typeface.BOLD);
        greeting.setGravity(Gravity.CENTER);
        addView(greeting);

        date = new TextView(context);
        date.setTextColor(DIM);
        date.setTextSize(14);
        date.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams dateParams = new LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT);
        dateParams.topMargin = dp(4);
        dateParams.bottomMargin = dp(22);
        addView(date, dateParams);

        EditText search = new EditText(context);
        search.setSingleLine(true);
        search.setHint("Search the web or type an address");
        search.setHintTextColor(DIM);
        search.setTextColor(MIST);
        search.setTextSize(16);
        search.setImeOptions(EditorInfo.IME_ACTION_GO);
        search.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI);
        GradientDrawable searchBg = new GradientDrawable();
        searchBg.setColor(INK);
        searchBg.setCornerRadius(dp(24));
        searchBg.setStroke(dp(1), LIFT);
        search.setBackground(searchBg);
        search.setPadding(dp(20), 0, dp(20), 0);
        LinearLayout.LayoutParams searchParams = new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, dp(52));
        searchParams.topMargin = dp(6);
        addView(search, searchParams);
        search.setOnEditorActionListener((v, action, event) -> {
            if (action == EditorInfo.IME_ACTION_GO || (event != null && event.getKeyCode() == android.view.KeyEvent.KEYCODE_ENTER)) {
                listener.onSearch(search.getText().toString());
                return true;
            }
            return false;
        });

        GridLayout grid = new GridLayout(context);
        grid.setColumnCount(4);
        grid.setUseDefaultMargins(false);
        LinearLayout.LayoutParams gridParams = new LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT);
        gridParams.topMargin = dp(28);
        addView(grid, gridParams);

        for (int i = 0; i < PICKS.length; i++) {
            addPick(grid, PICKS[i][0], PICKS[i][1], i);
        }
    }

    private void addPick(GridLayout grid, String name, String url, int index) {
        LinearLayout cell = new LinearLayout(getContext());
        cell.setOrientation(VERTICAL);
        cell.setGravity(Gravity.CENTER_HORIZONTAL);
        GridLayout.LayoutParams params = new GridLayout.LayoutParams();
        params.width = 0;
        params.height = GridLayout.LayoutParams.WRAP_CONTENT;
        params.columnSpec = GridLayout.spec(index % 4, 1f);
        params.setMargins(dp(6), dp(8), dp(6), dp(8));
        grid.addView(cell, params);

        TextView tile = new TextView(getContext());
        tile.setText(name.substring(0, 1).toUpperCase(Locale.ROOT));
        tile.setTextColor(MIST);
        tile.setTextSize(22);
        tile.setTypeface(null, android.graphics.Typeface.BOLD);
        tile.setGravity(Gravity.CENTER);
        GradientDrawable tileBg = new GradientDrawable();
        tileBg.setCornerRadius(dp(16));
        tileBg.setColor(0x14FFFFFF);
        tileBg.setStroke(dp(1), 0x24FFFFFF);
        tile.setBackground(tileBg);
        LinearLayout.LayoutParams tileParams = new LinearLayout.LayoutParams(dp(56), dp(56));
        tileParams.bottomMargin = dp(8);
        cell.addView(tile, tileParams);

        TextView label = new TextView(getContext());
        label.setText(name);
        label.setTextColor(MIST);
        label.setTextSize(12);
        label.setMaxLines(1);
        label.setEllipsize(android.text.TextUtils.TruncateAt.END);
        cell.addView(label);

        cell.setOnClickListener(v -> listener.onPick(url));
    }

    void refresh() {
        int hour = new Date().getHours();
        String greetingText = hour < 5 ? "Burning the midnight oil" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening";
        greeting.setText(greetingText);
        date.setText(DateFormat.getDateInstance(DateFormat.FULL).format(new Date()));
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
