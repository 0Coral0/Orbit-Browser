# Orbit Mobile

These are platform-native mobile implementations of Orbit, deliberately separate from the desktop `wry` windowing code. Android uses `WebView`; iOS uses `WKWebView`.

Because Orbit is a browser, it can load both `https` and legacy `http` sites. Use `https` whenever a site supports it; unencrypted HTTP connections do not protect what you send or receive.

Both apps support:

- URL-or-search omnibox with safe `http`/`https` navigation
- Multiple tabs, session restoration and a new private tab
- Back, forward, reload, stop, progress and pull-to-refresh / native scroll
- Local bookmarks, share sheet, find-in-page and a desktop-site toggle
- Native upload and download handoff
- Temporary non-restored tabs (iOS uses an in-memory web-data store; Android avoids saving their session or cache)

They do not claim to bypass platform sandboxing, tracking restrictions, or web-site access controls.
