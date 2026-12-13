# Orbit

Orbit has a native Rust desktop browser plus native Android and iOS mobile apps. Each platform uses its system web engine and keeps browser data on-device.

## Desktop (Windows)
1. Install Rust: https://rustup.rs (already installed? run `rustup update`, this needs a recent version)
2. In this folder:

    cargo run --release

The first build takes a few minutes. Windows 11 already has the WebView2 runtime.

## Files
- `src/main.rs`  window, one webview per planet (tab), and the glue to the UI
- `ui/index.html`  the browser UI (planets bar, address bar, homepage, loading solar system)

The UI is baked into the program, so after editing `ui/index.html` run `cargo run --release` again.

Shortcuts: Ctrl+T new planet, Ctrl+W close, Ctrl+L address bar, Ctrl+R reload,
Alt+Left/Right back/forward, Ctrl+Tab / Ctrl+Shift+Tab next/previous planet.

## Mobile

The native mobile apps live in [`mobile/`](mobile/). They share the same product behaviours: a secure omnibox, multiple tabs, back/forward/reload, progress indication, bookmarks, find-in-page, page sharing, desktop-site mode, downloads/file uploads, session restore, and a private-tab option.

### Android

Open `mobile/android` in Android Studio (JDK 17 and Android SDK 35), let Gradle sync, then run the `app` configuration on an emulator or Android device. The app needs only the `INTERNET` permission.

### iOS

On a Mac, install [XcodeGen](https://github.com/yonaskolb/XcodeGen), then run the following from `mobile/ios`:

```sh
xcodegen generate
open OrbitMobile.xcodeproj
```

Choose an iPhone simulator or a signed device and run the `OrbitMobile` scheme. iOS builds must be produced on macOS with Xcode. Use Xcode 26 or newer to compile the Liquid Glass implementation; the app deployment target remains iOS 16.

On iOS 26 and later, Orbit’s controls use SwiftUI Liquid Glass and blend as a grouped glass surface. Earlier supported iOS versions retain the same layout with a translucent material fallback.

## Validation

```sh
cargo check
cargo test
```
