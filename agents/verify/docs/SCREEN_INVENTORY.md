# Screen inventory

The Flutter app uses Home / Activity / Help after activation, with secondary pages reached through a header action or back navigation. No setup key, QR or tenant-human login is present.

| State | Implementation | Evidence |
|---|---|---|
| Welcome | Portal instructions and optional configured portal action | Flutter widget tests/render |
| Verified link received | Trusted origin/path/ticket validation, explicit claim | Contract + widget tests |
| Fingerprint approval | Full SHA-256 SPKI fingerprint and manual activation | Ed25519 contract + widget render |
| Activation progress | Disabled duplicate action, loading indication | Widget tests/render |
| Home without current posture | Enrolled state, first-check action | Widget tests/render |
| Scanning | Loading state, evidence limitations | Widget tests/render |
| Compliant | Current server score, policy version, validity, portal handoff | Server + Dart contract tests |
| Noncompliant | Current failure findings and human remediation | Server + widget tests |
| Unknown/expired | No current score, new check/support guidance | Expiry contract + model tests |
| Remediation | Explanation, configured guidance and recheck | Widget render |
| Activity | Bounded session-local result list | Dart + widget tests |
| Empty activity | Clear no-history message | Widget tests/render |
| Device details | Public device ID copy, version, installation, owner/group | Widget render |
| Certificate handoff | Guidance and optional 24online link only | Widget tests/render |
| Help/privacy/diagnostics | Institution support, minimized data disclosure | Widget tests/render |
| API/connectivity error | Sanitized explanation, retry through original action | Dart transport + widget render |
| Local reset confirmation | Explicit local-only warning, Cancel and Reset | Widget tests/render |

Phone 360px and desktop 1280px widths, at both 100% and 200% text scale, are exercised for the main states. Three-tab navigation, certificate guidance and cancel/confirm reset are tested by interaction. Native screen-reader, physical-device gesture, keyboard and permission testing remains necessary.

`test/widget-renders/` contains images rendered by Flutter's widget-test engine when capture is explicitly enabled. They are **not screenshots from installed native builds**. Generated browser/static mockups are not used as native evidence. `docs/devicetrust/screenshots/` at the repository root contains real browser captures of the Spring operator console. Native screenshots are pending native build/toolchain/device availability.

Capture command: `flutter test --no-pub --update-goldens --dart-define=CAPTURE_SCREENS=true test/capture_test.dart`. The optional local Segoe UI font is loaded for readable Windows renders and is not redistributed with this project. These manual capture fixtures are intentionally skipped during the normal deterministic test suite.
