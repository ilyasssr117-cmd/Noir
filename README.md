# NOIR Flutter

Universal video aggregator app (iOS glass design). Home feed loads videos on launch,
bottom bar: Home / Search / Settings. Favorites & History inside Settings/Library.
Sources are internal only and never shown in the UI. No fake results: blocked or
no-result sources contribute nothing.

## Run
```bash
flutter pub get
flutter run
```

## Android APK
```bash
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

## iOS / IPA (Mac + Xcode required)
The `ios/` folder is the user's own Runner + DownloadActivity Live Activity/widget,
display name set to NOIR, bundle id kept as-is for signing.
```bash
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release
# or open ios/Runner.xcworkspace in Xcode, select your team, Archive.
```
Unsigned IPA for sideloading tools:
```bash
flutter build ios --release --no-codesign
mkdir -p Payload && cp -r build/ios/iphoneos/Runner.app Payload/
zip -r NOIR.ipa Payload
```

## Notes
- Search: 167 internal sources in parallel batches, early streaming results,
  exact-phrase ranking first, no-result pages discarded, relevance filter,
  ad/preview stream filtering, strongest mp4 extraction chain, embed last resort.
- Referer header is always sent on HTTP requests and video playback.
- Not compiled in the build environment (no Flutter SDK there): run
  `flutter analyze` first on your machine.
