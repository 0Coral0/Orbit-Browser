# Orbit for Android and iPhone

Both apps load the same Orbit UI as Windows: `../orbit-rust/ui/shared.css`, `shared.js`, `sync.js`, `welcome.html`,
plus the phone layout in `web/mobile.html`. Each platform draws the toolbar its own way.

| | Android | iPhone / iPad |
|---|---|---|
| Toolbar | Orbit toolbar at the bottom, in the UI | Floating **Liquid Glass** bar, native (iOS 26+; system blur on older iOS) |
| Page area | Sits between the status bar and the toolbar. Real window insets (status bar, gesture or button navigation bar, cutout, keyboard) are applied as padding, so nothing is hidden | Pages are full screen under the bar and scroll beneath the glass; the bottom scroll inset keeps the last line reachable. Safe areas and the Dynamic Island are respected |
| First run | The welcome page, adapted for phones | Same |

## Android
1. Install Android Studio. Open the folder `orbit-mobile/android`. Let it sync (accept the Gradle download).
2. Run on a device or emulator. For a shareable file use *Build > Build Bundle(s) / APK(s) > Build APK(s)*.
3. Orbit can be chosen as the default browser in Android's settings.

## iPhone (built on GitHub, no Mac needed)
1. Put this whole folder in a GitHub repository (the workflows live in `.github/workflows`).
2. Open the **Actions** tab, choose **iOS build**, press **Run workflow**. When it finishes, download the
   artifact **Orbit-iOS-unsigned-ipa**. The build log is uploaded too.
3. The `.ipa` is a real device build (iphoneos SDK) but **unsigned**. Install it by signing with your own Apple ID using
   [Sideloadly](https://sideloadly.io) or [AltStore](https://altstore.io). A free Apple ID works; the install lasts 7 days
   and then needs refreshing. No certificates or secrets are stored in the repository.
4. Deployment target is iOS 15.0. The Liquid Glass bar appears on iOS 26 and later.

## Sync between devices
Settings > Sync on every device. See `../docs/SYNC.md`.

## Not finished
* iOS: file downloads are not handled yet. Fullscreen video, camera/microphone and location prompts are not wired up.
* Android: fullscreen video and permission prompts are not wired up. Keyboard handling on Android 10 and older relies on `adjustResize`.
* No tab strip on phones: planets are reached through the planets button (count badge).
* Not built or run by me. Expect a few compile or layout fixes on the first build.
