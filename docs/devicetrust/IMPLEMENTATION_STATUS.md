# Implementation and validation — 26 October 2026

Release classification: **tested backend / Flutter integration pilot**, not a complete five-platform production release. The full NEW_UPDATE acceptance matrix requires proprietary 24online systems, signing identities and physical devices which were not supplied.

## Implemented

| Phase | Delivered |
|---|---|
| 0 — Review | Actual checkout review, dependency/endpoint baseline, missing-archive reconciliation, successful initial build with 360 tests |
| 1 — Boundary | DeviceTrust artifact/branding, operator console, default-retired legacy APIs/workers, permanent setup-key/QR 410, preserved V001–V028, secure seed-operator migration/bootstrap, required JWT secret, Secure operator cookies |
| 2 — Enrollment | Scoped bcrypt-protected machine credentials, return-once issuance, expiry/revoke/grace rotation and metadata; five-minute hashed-ticket sessions; exact key/portal approval; Ed25519 challenge activation; persistent retry limits and bounded request budgets |
| 3 — Policy/evidence | Versioned simple policies, server-owned platform applicability, check remediation, optimistic publication, immutable policy/snapshot history, authenticated signed reports, concurrency/ordering/replay rejection, new score from 100 each scan, fail-safe expiry/policy/de-enrollment reads |
| 4 — Reporting/integration | Tenant/subscriber/device/current/history pull APIs, bounded cursor pagination, Java SDK, authenticated-portal adapter boundary, generated OpenAPI, HTTP/PostgreSQL fixtures and real Flutter-to-Java round trip |
| 5 — Verify | Real Flutter source and official five-OS runners; trusted links, secure identity persistence, current result/remediation, three tabs, privacy/diagnostics, explicit local reset; Kotlin/Swift/desktop evidence paths; native configuration scripts; analysis/tests/widget renders |
| 6 — Operations | Upgrade/fresh migration tests, secure deployment/bootstrap/rollback runbooks, low-cardinality API latency/status metrics, audit and last-used visibility, CI workflow source, explicit private-Wi-Fi debug setup |

No AAA/RADIUS, network policy dispatcher, access decision, certificate signer/CA or fabricated private certificate API was added. The proprietary 24online code was not supplied or modified. Certificates are guidance/portal handoff only.

## Actual commands and outcomes

| Command/check | Actual outcome |
|---|---|
| Initial `mvn clean verify -Dskip.installnodenpm=true -Dskip.npm=true` with JDK 25 | PASS; 360 existing tests, production/test compilation and packaged application |
| `mvn clean verify` including Node installation, npm ci and browser JS/CSS processing | PASS; full lifecycle including real PostgreSQL migration test |
| Final `mvn verify -Dskip.installnodenpm=true -Dskip.npm=true` after hardening and Wi-Fi changes | PASS; 371 tests, 0 failures/errors/skips, packaged JAR |
| MigrationUpgradeTest on isolated PostgreSQL 18.1 | PASS; V028 upgrade and fresh schemas, historical tenant preserved, seed admin disabled, checksum validation/repeat migration |
| `pwsh -File tools/devicetrust/run-integration.ps1` | PASS; eleven real Java/HTTP/PostgreSQL contract cases, one real Flutter client enrollment/assessment/remediation/de-enrollment case and Chrome console workflow |
| Same script with `-WifiPilot` | PASS; the eleven HTTP/PostgreSQL cases, real Flutter client case and Chrome console checks also pass with explicit private-IP session links |
| `flutter analyze --no-pub` | PASS, no issues after the Wi-Fi change |
| `flutter test --no-pub` | PASS; 11 main tests, 2 explicitly opt-in cases skipped; capture and real-backend tests were run separately |
| `flutter test --no-pub --dart-define=LIVE_BACKEND=true test/live_backend_test.dart` | PASS against the real Java/PostgreSQL backend; approved SPKI, activation challenge, signed snapshot, score 0 → 100, subscriber projection and de-enrollment invalidation |
| `python -m unittest discover -s agents/verify/tool -p 'test_*.py'` | PASS; 2 association/configuration tests |
| `flutter test --no-pub --update-goldens --dart-define=CAPTURE_SCREENS=true test/capture_test.dart` | PASS; 19 real Flutter widget renders; not installed-native screenshots |
| Real Windows evidence probe | Firewall PASS, Defender real-time AV PASS, encryption/screen-lock/patch UNKNOWN on this host; no settings changed |
| `flutter build web --release --no-pub` | PASS; browser installation notice only, no web enrollment agent |
| `flutter build windows --release --no-pub` | Blocked at symlink support; doctor also reports missing Visual Studio Desktop C++ tools |
| Android debug build with JDK 21 | PASS; initial native debug build and a second Wi-Fi-configured APK build. Gradle installed NDK 28.2.13676358, Build-Tools 36, platform 35 and CMake 3.22.1. The local Wi-Fi rebuild completed in 72.7 seconds. |
| iOS/macOS/Linux native builds | NOT RUN; appropriate Apple/Linux hosts and signing/dependency runners unavailable |
| Docker image/production Compose/Helm/HA | NOT VALIDATED; installed Docker CLI cannot reach a running daemon; no untested full-stack image is claimed |
| Hosted GitHub workflow | Source added; not executed on GitHub in this session |

Ignored local command output is in tmp/devicetrust-*.log and tmp/flutter-*.log. Do not distribute logs or treat them as a substitute for the report. Initial PowerShell -D quoting, invalid numeral-leading scheme, default widget-test font loading, and analyzer issues were fixed and rerun. No test success was inferred from code inspection.

## Current local configuration

At the user's request, use Wi-Fi IPv4 **192.168.254.246**, API `http://192.168.254.246:8080/v1`. See [LOCAL_WIFI_PILOT.md](LOCAL_WIFI_PILOT.md), `agents/verify/config/local-wifi.json` and `ops/devicetrust/start-local-wifi.ps1`. Private-IP HTTP requires explicit backend pilot opt-in and Flutter debug mode. Release mode rejects the flag; default integration transport remains HTTPS. No real portal return URL or release-domain/store identity was invented.

## Produced artifacts

* `target/24onlinemdm.jar` — executable Java service, historical filename retained.
* `agents/verify/build/web/` — compiled browser notice, not a native posture client.
* `docs/openapi/devicetrust-openapi.json` — generated new-product API contract; unreachable legacy schemas pruned.
* `agents/verify/test/widget-renders/*.png` — 19 explicitly labeled Flutter widget-test renders.
* `docs/devicetrust/screenshots/operator-desktop.png`, `operator-mobile.png` — real Chrome operator-console captures with issued secrets hidden.
* `agents/verify/build/app/outputs/flutter-apk/app-debug.apk` � real Android 0.3.0 debug APK configured for the requested Wi-Fi IP; debug signed, not a production release. Package/label verified with aapt; actual minimum SDK is 24.
* Exact byte sizes and SHA-256 hashes: [ARTIFACTS.json](ARTIFACTS.json). Exact source inventory: [CHANGED_FILES.md](CHANGED_FILES.md).

## Required external work and remaining release gaps

1. Integrate the reference portal adapter with the actual authenticated 24online subscriber session, CSRF/ownership checks and human fingerprint approval. The real 24online source and deployment are absent.
2. Supply and validate the existing 24online VPN certificate API and native installation requirements separately. Test EAP-TLS/Wi-Fi/VPN same-key behavior per platform. No certificate lifecycle/network action exists in DeviceTrust.
3. Complete native packaging, release signing, trusted app distribution and physical cold/warm link tests for each target OS. App Store identifiers, Android release fingerprints, Apple teams, Windows signing and macOS notarization were not supplied. The Android debug APK builds successfully; real-device screenshots and signed releases remain pending.
4. Replace the software exportable signing seed with non-exportable platform keys where required, and add attestation/managed independent evidence for hostile-endpoint assurance. Signed agent JSON alone is not tamperproof posture.
5. Validate per-OS evidence scopes and permissions. Unmanaged iOS restrictions remain UNKNOWN. Windows probes cover Microsoft Defender and OS volume only. macOS/Linux adapters are source-level implementations untested on those OSs. SECURITY_PATCH/OS release requirements need agreed evidence semantics/version thresholds rather than fabricated PASS.
6. Device tokens expire under the existing TTL (default seven days). This pilot requires a fresh portal enrollment after expiry and operational reconciliation of abandoned/old enrollments. Automatic device-key credential recovery/renewal is not implemented.
7. Establish production retention/deletion/export jobs, dedicated database roles, secret-manager/mTLS/ingress controls, distributed rate limiting, backup/failover and performance/UAT evidence. The new metrics and audit do not constitute an HA/load certification.
8. The pre-existing tracked CURRENT_CREDENTIALS.txt and tools/ops/mdm.dump were not read, moved or included in generated application artifacts. They remain an owner-managed repository secret/data cleanup and rotation concern; do not include them in any delivery archive or production source export.
9. Migration lineage caveat: this checkout ends at V028. The V029–V031 archive described by NEW_UPDATE is absent. Do not apply this branch over that separate archive's installation without reconciling schemas/checksums. Existing historical records in this lineage are preserved.

The implementation should be reviewed and piloted before production. See [CODE_REVIEW.md](CODE_REVIEW.md), [ARCHITECTURE.md](ARCHITECTURE.md), [API_CONTRACT.md](API_CONTRACT.md), [DEPLOYMENT.md](DEPLOYMENT.md) and the agent's support/security documents for concrete interfaces and limits.
