# Orbit Mobile

Orbit Mobile uses native Android and iOS browser shells with the Orbit visual system: the ink/dusk/lift/mist palette, orbit logo, animated loading feel, tab pills, bottom toolbar, homepage shortcuts, and mobile-safe layouts.

## Android

- Java + `WebView`
- Top tab strip with close buttons and private tabs
- Bottom navigation toolbar with back, forward, reload, omnibox, and menu
- Orbit homepage with animated logo, greeting, search, and shortcut tiles
- Bookmarks, share, find-in-page, desktop-site mode, downloads, uploads, and session restore

Build with Android Studio or Gradle:

```sh
cd mobile/android
gradle :app:assembleDebug
```

Requires JDK 17 and Android SDK 35.

## iOS

- SwiftUI + `WKWebView`
- Liquid Glass controls on iOS 26 with material fallbacks on earlier versions
- Top tab pills and bottom glass toolbar
- Orbit homepage with animated logo, greeting, search, and shortcut tiles
- Settings for theme, accent, search engine, and greeting name
- Bookmarks, share, find-in-page, desktop-site mode, private tabs, and session restore

Generate the Xcode project on macOS:

```sh
cd mobile/ios
xcodegen generate
open OrbitMobile.xcodeproj
```

The GitHub Actions workflow builds an unsigned IPA for sideloading.
