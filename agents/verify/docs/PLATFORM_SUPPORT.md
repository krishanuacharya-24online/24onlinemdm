# Platform evidence and build matrix

This is an integration pilot. No signed native distribution or physical OS link test has been completed.

| Platform | Implemented checks | Unavailable evidence | Tool/device verification |
|---|---|---|---|
| Android | Kotlin SCREEN_LOCK via KeyguardManager.isDeviceSecure (API 23+) | System firewall, AV, encryption/patch-policy proof remain UNKNOWN | Debug APK built successfully with NDK/Build-Tools/platform/CMake dependencies provisioned; app minimum SDK 24; no physical-device test |
| iOS/iPadOS | Swift channel with explicit UNKNOWN for unobservable system checks | No invented firewall, AV, encryption or passcode PASS | Needs Xcode/macOS, signing entitlements and physical devices |
| Windows | ActiveStore firewall profiles, OS-volume BitLocker, Microsoft Defender real-time protection | Permission failures, unsupported tools, third-party AV, screen-lock and patch policy -> UNKNOWN | Real host probe executed; C++ toolchain and Developer Mode/symlink support missing for app build |
| macOS | Strict fdesetup status and application firewall global state parsers | Permissions/sandbox/tool/version differences, AV, patch/lock -> UNKNOWN | Requires macOS runner, sandbox/keychain/link testing, both architectures and notarization |
| Linux | UFW active/inactive; encrypted root block ancestry via findmnt/lsblk | Non-UFW firewall, permission failure, unfamiliar storage, patch/lock/AV -> UNKNOWN | Requires Linux GTK/libsecret toolchain and distro test matrix |

All outcomes are signed by the approved device key, but are still self-reported agent evidence. The server owns applicability, penalties and mandatory flags. No agent can exempt a required check by declaring it unsupported. Missing checks produce UNKNOWN. Policies requiring unsupported iOS evidence will remain UNKNOWN by design.

Flutter 3.47.8 / Dart 3.13.7 were installed for this work, with pubspec.lock pinning resolved packages. Official runners were generated for Android/iOS/Windows/macOS/Linux and a non-enrolling browser notice. The web build is not a sixth device agent and does not persist enrollment credentials.

Association files are generated only with a real owned HTTPS hostname, release Android certificate fingerprint and Apple app identifier. `tool/configure_native.py` creates portal/.well-known assets and Apple build settings; it does not publish or verify them. Android Gradle also reads VERIFY_LINK_HOST from the build environment. Windows uses a valid `onlineverify` scheme and signed per-user protocol registration. Linux forwards cold launch arguments and later GLib command-line events; this source integration remains uncompiled here. macOS uses Universal Links and a configured URL scheme. Signed native cold/warm launch, reset, secure storage and posture permission denial must be exercised on each actual target before release.
