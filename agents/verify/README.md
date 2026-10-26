# 24online Verify 0.3.0

Flutter companion app for **24online DeviceTrust**, with Android, iOS/iPadOS, Windows, macOS and Linux runners. This source was created because the Flutter repository referenced by NEW_UPDATE was not present in this checkout.

The journey is: authenticated 24online portal → trusted HTTPS app link → explicit fingerprint approval → device-key activation → signed fresh assessment → server result/remediation → return to 24online. There is no app login, setup key, QR, tenant secret or certificate service.

Current user-requested debug configuration: **http://192.168.254.246:8080/v1**. See [local Wi-Fi pilot](../../docs/devicetrust/LOCAL_WIFI_PILOT.md); use `--dart-define-from-file=config/local-wifi.json` for a debug build.

## Build

Flutter 3.47.8 / Dart 3.13.7 were used. Commit pubspec.lock and build on an appropriate native runner.

```text
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

Distribute only with actual owned values:

```text
flutter build apk --release --dart-define=VERIFY_API_BASE=https://YOUR_OWNED_API/v1 --dart-define=VERIFY_LINK_HOST=YOUR_OWNED_LINK_HOST --dart-define=VERIFY_PORTAL_RETURN_URL=https://YOUR_24ONLINE_PORTAL
flutter build windows --release --dart-define=VERIFY_API_BASE=... --dart-define=VERIFY_LINK_HOST=...
flutter build macos --release --dart-define=VERIFY_API_BASE=... --dart-define=VERIFY_LINK_HOST=...
flutter build linux --release --dart-define=VERIFY_API_BASE=... --dart-define=VERIFY_LINK_HOST=...
flutter build ios --simulator --no-codesign --dart-define=VERIFY_API_BASE=... --dart-define=VERIFY_LINK_HOST=...
```

These are configuration templates, not real service addresses. No production server was silently selected. The app shows configuration guidance if required definitions are missing. The browser build intentionally does not enroll devices.

Before native distribution, set VERIFY_LINK_HOST in Android's build environment and generate Apple association settings with `python tool/configure_native.py --link-host <owned-host> --android-sha256 <real-release-fingerprint> --apple-app-id <TEAMID.bundle.id>`. Publish portal/.well-known files on that host with application/json over HTTPS and no redirects. Use the actual same bundle ID in the signing project. Set Apple signing entitlements and team in Xcode, verify keychain accessibility and signed cold/warm links on physical devices.

Android release signing uses protected CI variables VERIFY_ANDROID_KEYSTORE, VERIFY_ANDROID_STORE_PASSWORD, VERIFY_ANDROID_KEY_ALIAS and VERIFY_ANDROID_KEY_PASSWORD; debug signing is never used for a release by default. Windows requires Visual Studio C++ tools, symlink support and signed executable/installer. `tool/register-windows-protocol.ps1` registers `onlineverify` only for a valid signed executable; `-Remove` unregisters the handler. Linux packages need GTK/libsecret and a verified signed installation before `tool/install-linux-handler.sh`. macOS requires signing/notarization and sandbox/keychain validation. No auto-updater or app store listing was fabricated.

## Verification and limitations

See [actual project results](../../docs/devicetrust/IMPLEMENTATION_STATUS.md), [17-state screen inventory](docs/SCREEN_INVENTORY.md), [platform evidence matrix](docs/PLATFORM_SUPPORT.md), [security](SECURITY.md), [integration notes](docs/INTEGRATION_AND_SECURITY.md) and [changelog](CHANGELOG.md).

The app's server requests include policyVersion and X-Device-Signature, extending the incomplete sample in NEW_UPDATE to meet the backend integrity requirement. The valid desktop URI scheme is `onlineverify`, because `24onlineverify` cannot be parsed as a legal scheme. The approved software key is stored in OS secure storage; non-exportable hardware keys and attestation remain open. Native package builds and physical-device/store/signing acceptance are recorded separately from Flutter analysis/widget tests.

Activity is session-local, capped at 100 entries. Token reset is local only. Device token expiry requires new portal enrollment in this release. Certificates, network access, Wi-Fi/VPN and subscriber entitlements remain with the existing 24online system. Contact the institution for its approved certificate workflow.
