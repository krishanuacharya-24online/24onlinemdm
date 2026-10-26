# Codex Master Prompt — 24online Verify v0.3.0

> **Copy this entire prompt into Codex with this repository opened at its root.**
> Treat the repository as the source of truth. Do not throw away working code, invent private 24online APIs, or turn Verify into a network access enforcement or PKI product.

## 0. Mission and deliverables

Ship an accessible, modern, minimal Flutter application named **24online Verify** for **Android, iOS/iPadOS, Windows, macOS and Linux**. Finish, build, test, and package the source provided in this repository. The app must provide a single clear journey:

**24online authenticated portal → verified app link → confirm device fingerprint → activate → fresh posture check → display authoritative DeviceTrust result → self-remediate/recheck → return to 24online for Wi-Fi/VPN onboarding.**

Keep the visual language already implemented: light neutral background, blue brand, soft status tints, rounded cards, one main CTA, short text, exactly three primary tabs after activation (**Home / Activity / Help**), and a responsive layout for desktop. Reduce clicks and unnecessary settings.

Produce, in order:

1. A successful Flutter/Dart build, static analysis and tests where SDKs exist; build each OS on an appropriate runner.
2. Working, device-tested native app-link/protocol handling and native posture adapter implementations; never invent PASS for missing evidence.
3. Verified backend enrollment/posture contract integration and error handling.
4. Screenshots *from actual Flutter builds* for each platform and required state; keep the existing HTML design previews clearly labeled as illustrations.
5. Release packaging (APK/AAB, iOS simulator build and eventually signed IPA, Windows installer, macOS signed/notarized app, Linux packages) with any unavailable signing dependencies explicitly documented.
6. Updated README, SECURITY.md, CHANGELOG, SCREEN_INVENTORY, platform check support matrix, and tests.

**Do not claim tests, native builds, or certificate integration succeeded unless you ran them and have output.**

## 1. Product boundaries — non-negotiable

- **24online Verify Flutter agent:** receive portal launch; claim and activate device; collect approved current device security evidence; upload assessments; display compliance, score, reasons and remediation guidance from DeviceTrust; provide user help, session-local activity and safe portal handoff.
- **24online DeviceTrust Java backend:** 24online machine-tenant authentication; device/user binding; checks and policy definition; current-only scoring; assessment freshness; reporting to authenticated 24online.
- **Existing 24online software:** subscriber and guest identity, captive portal, certificate authority and lifecycle in in-house VPN solution, EAP-TLS/VPN auth, VLAN/ACL/bandwidth authorization, quarantine and network enforcement, RADIUS CoA/Disconnect, accounting and billing.
- **Never add to Verify or DeviceTrust:** setup keys, QR enrollment, Sidecar human tenant login, tenant secrets in client apps, new CA/PKI, certificate issuance/renewal/revocation, RADIUS/AAA proxy, VLAN/ACL/bandwidth configuration, CoA/Disconnect, or billing actions.
- **VPN/Wi-Fi certificate handoff:** show a *guidance + optional configured 24online portal link* until a documented proprietary 24online API and OS installation requirements are supplied. Never fake certificate setup or assert that one certificate works on every target OS.

## 2. Read the existing repository before editing

Review:

- `lib/src/ui/verify_app.dart` — registration states and all user-facing Flutter pages
- `lib/src/ui/components.dart` — theme, rounded surfaces, status cards, navigation building blocks
- `lib/src/models/compliance.dart` — read-only server result projection and remediation mapping
- `lib/src/coordinator.dart`, `api.dart`, `launch.dart`, `secure_identity.dart`
- `lib/src/posture.dart`, `desktop_posture.dart`
- `tool/create_platforms.sh`, `tool/configure_native.py`, desktop protocol installer scripts
- `portal/` verified-link association files and portal example
- `docs/SCREEN_INVENTORY.md`, `docs/INTEGRATION_AND_SECURITY.md`
- `design/24online_verify_walkthrough.html` and design screenshots (they are **not compiled Flutter screenshots**)
- `test/*.dart`, `.github/workflows/flutter-ci.yml`

**Current baseline:** Flutter runners may need generation with the official SDK; code has not yet been compiled in the original authoring environment. The supplied project is application source plus design previews, not a signed distribution.

## 3. Every screen and transition to complete

Implement and test the 17 UI states described in `docs/SCREEN_INVENTORY.md` and the HTML walkthrough. They intentionally map to fewer primary navigation destinations:

- Welcome (no registration, portal action)
- Verified portal link received (claim)
- Portal fingerprint approval (show precise fingerprint and manual activate)
- Activation in progress
- Home with no current posture
- Posture scanning/loading
- Compliant result (current score, validity, portal handoff)
- Noncompliant result (current score, failed checks)
- Unknown/expired result (no fake pass)
- Remediation with readable instructions and rescan
- Activity with session-local checks only (backend does not currently offer agent history)
- Empty activity
- Device details with device ID copy, version, tenant, owner/group when available
- Wi-Fi/VPN certificate *handoff guidance only*
- Help, privacy, diagnostics, institution support pointers
- API/activation/connectivity error recovery
- Explicit warning/confirmation for local-token reset (NOT remote device deletion)

Interaction requirements:

- Only three primary tabs: Home, Activity, Help. Device details from header/home; other pages use back.
- Loading spinner/progress and disabled duplicate requests. No success claims until backend success.
- Error UX never displays token, ticket, challenge, secret, raw HTTP body or stack trace.
- Correct responsive layout on narrow phones and on desktop, accessibility semantics, scalable text, color contrast, screen-reader labels, keyboard and focus navigation.
- Keep animations subtle; support reduced motion. Screens cannot overflow on small screens or at 200% font scale.
- Do not introduce in-app social login, setup keys, manual tenant registration, or device purchase flows.

## 4. Exact current backend contract

The DeviceTrust root is a configured owned HTTPS origin ending in `/v1`. The existing Dart API client rejects redirects and cross-origin endpoints and limits response bodies. Retain those protections.

Portal produces a one-time link like:

`https://verify.example.org/onboard/{UUID}?ticket={opaque_ticket}&tenant={public_tenant_id}`

The public `tenant` is **not a tenant secret**. Validate scheme, trusted host, path, UUID, token constraints and duplicate query params; support the desktop `24onlineverify://launch?url=<encoded verified HTTPS link>` wrapper only after strict validation of the embedded HTTPS origin.

- `POST /v1/agent/app-link/sessions/{id}/claim`: body `{launchTicket,publicKeySpki,agentId,platform,deviceLabel,deviceFingerprint}`; expect server state `CLAIMED`, `activation_challenge`, and matching SHA-256 SPKI fingerprint.
- Authenticated 24online portal verifies/subscriber-binds the claim **server-to-server** and displays matching fingerprint. Neither tenant secret nor human login reaches the Flutter agent.
- `POST /v1/agent/app-link/sessions/{id}/activate`: signed challenge `24online-sidecar-activate-v1:{tenant}:{sessionId}:{challenge}` from the enrolled Ed25519 key, body `{launchTicket,challengeSignature}`; response contains `enrollmentNo` and `deviceToken`. Persist device credential in OS secure storage. Future work: non-exportable hardware-backed key and attestation.
- `POST /v1/agent/device-trust/assessments` with header `X-Device-Token`, body `{assessmentId: UUID,deviceId:enrollmentNo,collectedAt:UTC_ISO8601,checks:[{code,outcome}]}`.
- Check outcomes strictly `PASS|FAIL|UNKNOWN|NOT_SUPPORTED`; never compute or send an authoritative score from Flutter. Unknown/unsupported mandatory evidence must not be silently treated as compliant.
- `GET /v1/agent/device-trust/devices/{id}/current` with the device token, returns the latest posture. Real server response fields: `posture_status`, nullable `score`, semicolon-delimited `reasons`, `collected_at`, `valid_until`, `enrollment_status`, `subscriber_id`, `user_group`, `device_label`, `policy_version`.
- Status enum `COMPLIANT`, `NON_COMPLIANT`, `UNKNOWN`. If server valid-until has passed or device has been de-enrolled, the UI must show UNKNOWN with no current score. History must not override the current state.
- The app cannot call the tenant-authenticated 24online de-enrollment endpoint. Do not fake removal by deleting a local token; route the user to 24online and explicitly label a local-only token reset.

Use actual backend code in the separately supplied DeviceTrust project when available rather than guessing new endpoints. Add contract tests with a realistic local mock server, including negative cases and playback/replay protection.

## 5. Current-only policy and evidence

The score is **always decided by DeviceTrust server from the current fresh evidence snapshot**. Old failures cannot accumulate. Persist historical evaluations for audit only. Check missing, unsupported, stale, denied-permission, API timeout and platform access restrictions explicitly; return `UNKNOWN` for an unavailable signal. DeviceTrust's institution policy determines whether a check is mandatory/applicable for each OS; agents cannot exempt themselves.

Audit the existing desktop probes and mobile MethodChannel bridges in `tool/configure_native.py` and native patches. Replace placeholders only with publicly documented, supported OS APIs. In particular, an ordinary unmanaged iOS app cannot inspect all system security settings; avoid invented firewall/AV/disk encryption PASS on iOS.

Suggested common evidence codes: `OS_RELEASE_METADATA`, `SECURITY_PATCH`, `FIREWALL`, `DISK_ENCRYPTION`, `ANTIVIRUS`, `SCREEN_LOCK`. For every platform implement a capability matrix: supported, limited, unknown, not-supported, required permission, OS minimum and test device. Do not change evidence code names without backend negotiation.

## 6. Platform requirements

- **Android**: Kotlin platform channel for supported posture APIs; app links with autoVerify, correct assetlinks.json using release signing certificate fingerprint, App Bundle, permissions minimization and tamper-resistant local token storage.
- **iOS/iPadOS**: Swift plugin/MethodChannel, Universal Links and entitlements, Keychain-backed device token, honest limited posture capability, app background limits; use Xcode/simulator and real devices.
- **Windows**: desktop Flutter + platform-safe Windows APIs for firewall/encryption and secure storage; URI registration under `24onlineverify`, Windows release signing/installer and removal cleanup.
- **macOS**: Apple Silicon + Intel, Swift native access where appropriate, FileVault/firewall limitations and entitlements, protocol/Universal Link flow, sign and notarize release.
- **Linux**: GTK Flutter, distro-specific capability checks (UFW/firewalld status vs general firewall), keyring support, `.desktop` URI handler and signed DEB/RPM where appropriate.
- Desktop `app_links` compatibility must be tested per target. If plugin does not support a target, implement and test a secure platform-specific URI relay; never assume the mobile-only method works there.

Never log secrets; no Android backup of private tokens; avoid exposing tokens to process arguments/URLs, insecure debug output and system clipboard. Portal launch ticket is short-lived and must not be included in analytics, crash dumps or browser referrers.

## 7. Cloud vs on-prem deployments

Configurable build-time `VERIFY_API_BASE`, `VERIFY_LINK_HOST`, and optional `VERIFY_PORTAL_RETURN_URL` (must be non-secret HTTPS). `VERIFY_LOCAL_HTTP` is test-only for localhost. Respect TLS certificates, DNS, MDM distribution policy and tenant boundaries. App-link association host must be public/HTTPS/verifiable even when DeviceTrust API lives on a private institutional network. Never change the API root after storing a device token without explicit fresh portal enrollment; existing coordinator binds device token to original API origin.

## 8. Build & validation commands (run, do not merely document)

Install Flutter stable, Android SDK/Gradle, Xcode, Windows C++ desktop tools and/or Linux GTK toolchains on the appropriate host. Do not claim that Linux can cross-compile iOS/macOS native apps.

```bash
# On the platform with Flutter installed; owned production hosts required for release:
export VERIFY_LINK_HOST=verify.yourdomain.example
bash tool/create_platforms.sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release \
  --dart-define=VERIFY_API_BASE=https://devicetrust.yourdomain.example/v1 \
  --dart-define=VERIFY_LINK_HOST=verify.yourdomain.example \
  --dart-define=VERIFY_PORTAL_RETURN_URL=https://portal.yourdomain.example/onboard
# linux host: flutter build linux --release ...
# Windows host: flutter build windows --release ...
# macOS host: flutter build macos --release ...
# Xcode host: flutter build ios --simulator --no-codesign ...
```

Review `tool/configure_native.py` against the generated Flutter runner format. Generate missing official runner files and pin/cache Flutter/dependency versions for reproducible builds. Fix Flutter analyzer errors before moving to packaging; be honest about tools missing in your environment. **Do not silently use example.org as a production server.**

Tests:

- Ed25519 SPKI encoding and challenge verification, actual backend contract, origin-binding, link host validation, duplicate params, ticket replay/revocation/timeout and approval refusal.
- Snapshot parse with backend actual snake_case fields; unknown status, expired result, device de-enrollment; nullable score; remediation messages.
- Flutter widget tests for each page and primary action; golden tests at phone and desktop sizes; accessibility, font scale, offline and no permissions.
- Server-controlled compliance: passing after remediation must immediately show fresh score independent of older results; prior session results never overwrite current outcome.
- Device token stored securely and cleared only after deliberate explicit action; no accidental certificate/network revocation implied.
- Integration test with a local mock backend: portal link → claim → portal approval → activation → assessment → read result → remediate/recheck → portal handoff.
- Signed app link tests on physical OS devices and certificate/VPN handoff only when proprietary contract supplied.

## 9. User experience / design acceptance

- App title: **24online Verify**. Do not use legacy MDMSidecar, Cloudpath, or unrelated brands in end-user UI.
- Design tokens approximately: blue `#255ADB`, ink `#142340`, background `#F6F8FC`, muted `#627089`; green/amber/red reserved for actual compliance state.
- Under 3 taps from launch link to claim/approval; one dominant action per view.
- Main page answers: “Am I verified?”, “What is wrong?”, “What next?”. Remediation should use simple, nontechnical language.
- Responsive mobile/desktop and iPad table sizes; no fake toggles or cosmetic buttons that do nothing.
- Screenshots made from real Flutter after native builds, kept separately from `design/*.png` (browser mockups).
- Maintain consistent accessibility semantics and large targets.

## 10. Required final handoff

Provide (a) changed-file list, (b) build matrix with actual commands/outcomes, (c) tests run, (d) screenshots for every major state, (e) outstanding integration API dependencies from 24online, (f) security caveats, (g) packaged artifacts actually produced with paths, and (h) deployment configuration checklist. If the environment lacks signing keys, Xcode, SDK or hardware, explicitly say those builds were not executed rather than claiming a complete production app.
