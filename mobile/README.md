# Orbit Mobile

The mobile apps are native shells around the same Orbit interface used by the desktop app. Android uses `WebView`; iOS uses `WKWebView`. The shared `ui/index.html` chrome renders tabs, settings, onboarding, the homepage, and loading states, while each open page is a native webview positioned inside the interface's content area.

Both apps support:

- The desktop Orbit tab strip, toolbar, homepage, welcome flow, settings, themes, search engines, and loading animation
- Multiple pages with titles, favicons, back/forward/reload, and session-safe navigation
- URL-or-search omnibox behaviour driven by the shared desktop settings
- Native page lifecycle events for loading, metadata, popups, downloads, and file choosers
- Platform back navigation and safe-area-aware layout

They do not claim to bypass platform sandboxing, tracking restrictions, or web-site access controls.
