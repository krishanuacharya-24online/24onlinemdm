# CODEX MASTER IMPLEMENTATION PROMPT — 24online DeviceTrust

> **Repository:** `24online-devicetrust` (updated ZIP supplied separately)  
> **Product name:** **24online DeviceTrust**  
> **Product type:** 24online Device Enrollment, Posture Assessment & Compliance Reporting Sidecar  
> **Mandatory boundary:** **NOT** a RADIUS server, NAC enforcement controller, VPN, billing platform or certificate authority.  
> **Target:** One product deployable as centralized cloud or on-premises at a 24online customer (for example, IIT Jodhpur).

## 0. INSTRUCTIONS TO CODEX — READ FIRST

You are acting as the lead architect, senior Java/Spring Boot developer, native device-agent developer, application-security reviewer, tester, release engineer, and migration engineer for **24online DeviceTrust**. Work **inside the supplied repository**. Review the complete source tree before modifying anything. **Do not start from an unrelated new framework.** Build real executable code, tests, stable interfaces, configuration, docs and migration scripts. Preserve historical records and existing deployment compatibility.

There are two repositories/systems: (A) this supplied **DeviceTrust** repository, and (B) separate proprietary **24online AAA/Billing/VPN** software, **not included** in this archive. Write 24online connector API contracts, SDK, fixtures, 24online portal sample and integration tests here. **Do not state that you modified the actual 24online AAA/RADIUS/VPN code unless its separate source has been supplied and built**. Do not fabricate VPN certificate-service APIs.

You should run commands, produce code and tests, and record actual results. Where JDK 25, Maven, PostgreSQL, Android SDK, Apple SDK, Windows/macOS signing or 24online source is absent, implement maximum independently testable functionality, name the exact missing dependency, and mark unfinished work accurately. Never call a pilot production-ready. Do not silently convert protocol requirements into mock functionality.

## 1. FINAL PRODUCT SCOPE — UNCHANGEABLE

DeviceTrust **owns only**:

1. Machine-to-machine tenant API authentication and tenant isolation for each 24online installation (tenant ID and tenant secret; rotation/audit/security).
2. Device enrollment sessions initiated by an already-authenticated **24online portal**; user never creates or signs into a Sidecar tenant-user account.
3. Native independent Android, iOS/iPadOS, Windows, macOS and Linux agent apps (capabilities conditional on OS permissions), signed app updates, app-link/URI handling.
4. Verified binding of enrolled device to tenant, 24online username/subscriber ID, user group, identity category (institutional/guest), device type/platform, current enrollment status.
5. Fresh, verifiable device posture evidence, simple tenant-configurable security requirements, deterministic current-only compliance score, evidence freshness and supported-platform rules.
6. Device-friendly remediation instructions, reassessment, current/historical posture visibility and audit.
7. Reporting **data only** to authenticated 24online, including device/subscriber binding, posture status `COMPLIANT`, `NON_COMPLIANT`, `UNKNOWN`, score, check-level findings, timestamps, version and enrollment status.
8. One codebase with configuration, packaging, security and monitoring for centralized CLOUD or ON_PREM deployments.

DeviceTrust **MUST NOT implement**:

- Network/RADIUS authentication, authorization, accounting (AAA), subscriber package/validity, payment or billing.
- Any VLAN/ACL/bandwidth or network-access authorization recommendation or instruction, Wi-Fi controller policy API, switch API, firewall changes, DHCP policy or network quarantine execution.
- RADIUS CoA, Disconnect-Request, session termination, access decisions or orchestration of network enforcement, even as a proposed outbound API. **24online does all of these independently.**
- Certificate authority, PKI signer, certificate generation, renewal, revocation, certificate database, certificate storage, private signing keys, EAP-TLS authentication server, VPN authentication server. **The existing in-house 24online VPN certificate service owns certificates and must be reused**. DeviceTrust can display read-only certificate metadata *if supplied by a separately agreed 24online API*, but must never manage a certificate.
- Setup keys, QR-code enrollment, manual tenant-user enrollment, required Sidecar user registration, duplicate subscriber directory.
- Historical score deltas, averaged/persistent penalties, access decisions named `ALLOW`, `BLOCK`, `QUARANTINE` as the Sidecar's authoritative compliance result.

**24online is authoritative for** subscriber login, group/guest identity, AAA/RADIUS, network policies, Wi-Fi and VPN entitlement, certificate generation/lifecycle through its VPN subsystem, EAP-TLS verification, billing/accounting, CoA/disconnect and all real enforcement. It consumes Sidecar's posture **facts** and decides independently.

## 2. REPOSITORY-SPECIFIC CODE REVIEW (START HERE)

Inspect and diagram:

- `pom.xml`: Spring Boot 4.1.0, Java 25, WebFlux, JDBC, Flyway, RabbitMQ; artifact ID renamed to `24online-devicetrust`, Java package `com.e24online.mdm` deliberately retained for upgrade compatibility.
- `src/main/java/com/e24online/mdm/onboarding/`: `TenantMachineAuth`, `AppLinkEnrollmentService`, `AppLinkOnboardingController`, `AppLinkFallbackController`. This is the existing machine-initiated app-link flow, including one-time ticket, portal approval and device-key proof-of-possession.
- `src/main/java/com/e24online/mdm/devicetrust/`: `CurrentComplianceEvaluator` (pure current-snapshot evaluation), `ComplianceReportingService` (device binding/current history/policy), `DeviceTrustAgentController`, `DeviceTrustIntegrationController`.
- `src/main/java/com/e24online/mdm/service/evaluation/TrustScoreCalculator`: prior incremental-score bug corrected locally by starting at 100, but old workflow and policy database graph remain. Do **not** allow legacy score or legacy `ALLOW/QUARANTINE/BLOCK` to become authoritative DeviceTrust V3 compliance.
- `src/main/java/com/e24online/mdm/service/WorkflowOrchestrationService`, `service/enrollment/EnrollmentManagementService`: legacy evaluation/remediation code and de-enrollment hook.
- Historical Flyway migrations `V029__nac_24online_sidecar.sql` and `V030__24online_app_link_enrollment.sql` are retained and **must never be changed or removed from an installation after being applied**. New `V031__devicetrust_compliance_reporting.sql` contains new reporting schema and expands enrollment context. Add V032+ for further modifications.
- `src/main/java/com/e24online/mdm/config/SecurityConfig.java`: WebFlux security matchers for versioned integration endpoints; all tenant API requests must be verified **in code**, not only permitAll at router level.
- `src/main/resources/application.yaml`, `docker-compose.yml`, `README.md`, `docs/devicetrust/ARCHITECTURE.md`, `docs/devicetrust/IMPLEMENTATION_STATUS.md`, `examples/device-trust-api.http`, `agents/*/README.md`.
- Existing legacy tenant user web/admin endpoints and old policy tables/views **still exist**. Migrate, disable, or retire them in a controlled feature-flagged path; they must not be required by the new product. Keep product-operator administration for registering installations.
- Old migration `V010__set_default_admin_password_to_admin.sql` contains a known bootstrap password hash: design a secure remediation and product-operator bootstrap **using new migrations / installation procedure**, never rewrite executed Flyway migrations. Document actual credential rotation.
- Agent directories currently contain specifications, NOT compiled apps. Do not claim native agents exist.

First deliver `docs/devicetrust/CODE_REVIEW.md` with dependency map, actual runtime endpoints, security risks, unused/deprecated code and an accurate compile/test baseline. Check for missing files before inventing class names. Then implement.

## 3. TARGET SYSTEM FLOW

**Step A — Subscriber identification in 24online:** User logs into 24online captive portal or institutional onboarding page. 24online resolves user group (Student/Faculty/Staff/Researcher/Guest etc.), trusted portal session ID, subscriber ID and active subscriber state. DeviceTrust MUST NOT trust a username provided directly by an unauthenticated app.

**Step B — Server-created enrollment:** An authenticated 24online installation calls the machine-tenant onboarding API with subscriber/portal session and group/guest context. DeviceTrust creates a cryptographically random single-use ticket expiring quickly. Return verified HTTPS launch link. No QR/setup key and no Sidecar user credentials.

**Step C — App launch or installation:** Portal shows an explicit `Check device`/`Open DeviceTrust` link. On a supported OS it opens the installed native app through verified Android App Links or Apple Universal Links, or signed desktop protocol handling. When absent, show Google Play, Apple App Store or desktop installer fallback; the user returns to the 24online portal and obtains a NEW session after installation. Never claim that iOS/Android browsers can force app installation or unconditional automatic launching.

**Step D — Device identity binding:** App generates its own device enrollment public/private key in platform-secure storage. It claims the ticket with public key; authenticated 24online portal approves exact key fingerprint; app signs a server challenge; Sidecar activates device with only a per-device token, never tenant secret. Bind approved account, guest/internal category, user group and device metadata. Implement replay rejection, ticket expiry, retry limits, cross-tenant isolation and key-substitution protections.

**Step E — Current assessment:** App collects one complete set of current platform-supported posture results, source and capture time. Sidecar validates device authorization, freshness, schema, evidence and policy version, calculates a new score from 100 **using this snapshot only**, stores immutable assessment history and updates latest status only if newer. No history influences scoring. Missing/out-of-date/unverifiable evidence => `UNKNOWN` (not pass). Mandatory current FAIL => `NON_COMPLIANT`. Failures can be remediated and score restored immediately by a new, verified PASS snapshot.

**Step F — Reporting only:** 24online reads latest posture result for the relevant device/subscriber using its tenant ID/secret through the DeviceTrust HTTPS API; Sidecar does **not** send ACL, VLAN, bandwidth, Disconnect or CoA instructions. 24online independently uses its subscriber/AAA/network/VPN policies, certificate status and current posture status to determine enrollment completion and access. DeviceTrust never grants Wi-Fi/VPN access.

**Step G — 24online's own certificates:** After its required conditions are satisfied, 24online and/or the agent communicates with the **existing 24online VPN certificate provisioning service** directly using a separately agreed secured API. 24online generates/manages certificates; agent installs them through supported OS workflows. Shared Wi-Fi/VPN certificate behavior requires 24online AAA EAP-TLS support, VPN client support and OS key accessibility tests; there is **no Sidecar PKI**.

**Step H — Lifecycle:** DeviceTrust handles rescan, expiration, remediation, de-enrollment posture invalidation and auditable history. 24online alone handles cert renewal/revocation and immediate/live network access actions.

## 4. DESIGN THE SIMPLE POLICY V3 (NOT THE OLD MDM RULE GRAPH)

Schema proposal:

- `devicetrust_policy_config(tenant_id, version, pass_score, max_age_seconds, updated_at)`;
- `devicetrust_policy_check(tenant_id, check_code, penalty, mandatory, enabled, ...)`;
- `devicetrust_assessment_history(assessment_id, tenant_id, enrollment_no, subscriber_id, policy_version, score, status, reasons, collected_at, assessed_at, valid_until)`;
- `devicetrust_current_assessment(tenant_id, enrollment_no, subscriber_id, assessment_id, policy_version, score, status, collected_at, valid_until, ...)`;
- device binding to verified 24online subscriber and portal session.

The V031 schema is a starting point. Plan OS-specific applicability as a **server-owned** policy field or separate rule, e.g. `WINDOWS`, `MACOS`, `ANDROID`, `IOS`, `LINUX`; agents cannot self-declare mandatory checks `NOT_SUPPORTED` to bypass controls. Define per-check remediation message and evidence source; prevent duplicate check codes.

Algorithm:

1. Accept only a complete, authenticated, fresh snapshot for one device (no history merge); reject late/duplicate assessment IDs and prohibit older `collectedAt` from overwriting a newer snapshot.
2. Initialize `score=100`. Deduct configured penalty for every **current** failed check, only once per enabled check. Clamp `[0,100]`. Passing a check never adds artificial bonus.
3. Missing/ambiguous/stale/untrusted mandatory evidence produces `UNKNOWN` (or `NON_COMPLIANT` only where an agreed explicit check policy says so). Unknown must never be reported as compliant. A mandatory explicit FAIL produces `NON_COMPLIANT` regardless of numerical score.
4. Otherwise: `COMPLIANT` if score >= tenant pass score; `NON_COMPLIANT` if below threshold. No decisions named `ALLOW`, `BLOCK`, `QUARANTINE` in authoritative posture API.
5. Old scores and audit data MUST NOT influence latest evaluation. If the next scan has all valid PASS checks, the score returns to 100 even if all previous scans failed.
6. Require tenant policy version; policy edit invalidates prior `COMPLIANT` posture until reassessed under new version. Enforce expiry at READ time too, returning `UNKNOWN` after `valid_until` regardless of worker health.
7. Persist immutable reasons, evidence origin, platform and policy version so administrators can explain every compliance decision. Ensure multi-tenant indexes and pagination. Add signed/attested evidence verification in a separate hardened path; do not trust client-reported posture against a compromised endpoint.

Critical tests: previous 0 → 100 after remediation, repeat failure does not double charge, negative deltas not accumulated, duplicate conflicting values, old/out-of-order payloads, malformed mandatory evidence, STALE/UNKNOWN, no configured checks, policy update, tenant cross-read attempts, de-enrolled device, and platform-specific unsupported check behavior.

## 5. 24ONLINE MACHINE-TENANT AUTHENTICATION

- A product operator creates a 24online tenant installation (tenant ID and secret). Store **only a slow password hash or KDF-protected hash of the secret**, return raw value once; use scopes/credential ID and active/revoked timestamps, rotation grace windows and IP/mTLS controls where practical.
- No tenant-user account, manual setup key, social-login surrogate or QR code for device enrollment. Product admin accounts can exist for operator configuration, but never act as subscriber identity.
- Server-to-server auth must validate both credentials on **every request**. Use HTTPS; apply per-tenant rate limit, replay/idempotency control, secure log redaction and audit.
- Agent authenticates using its *own device-bound credential* obtained after public-key challenge; never include tenant secret in app, deep link or download.
- One 24online installation must not read another tenant's subscribers, policy versions or assessments. Add negative integration tests.
- Support CLOUD and ON_PREM without a global shared push token. 24online tenant-authenticated result READ/pagination works with private 24online deployments; add a durable tenant-scoped change cursor only if justified, and ensure it returns posture data, not network enforcement commands.

## 6. API CONTRACTS — KEEP THEM COMPLIANCE-ONLY

All API paths below are proposed DeviceTrust integration APIs; not pre-existing public 24online APIs. Use `/v1` prefix and maintain OpenAPI schema, versioning, field validation and structured error codes.

### Server: 24online → DeviceTrust (headers `X-Tenant-Id`, `X-Tenant-Secret`)

```http
POST /v1/integrations/24online/onboarding-sessions
Content-Type: application/json
{"subscriberId":"student123", "portalSessionRef":"authenticated-portal-session", "userGroup":"STUDENT", "identityCategory":"INTERNAL"}
```

Returns `{session_id, launch_url, state, expires_at}`. Follow with portal approval API and status API. Do not put subscriber password/tenant secret in URL.

```http
PUT /v1/integrations/24online/device-trust/policy
Content-Type: application/json
{"passScore":80,"maxAgeSeconds":600,"checks":[{"code":"FIREWALL","penalty":40,"mandatory":true},{"code":"DISK_ENCRYPTION","penalty":15,"mandatory":false}]}
```

```http
GET /v1/integrations/24online/device-trust/policy
GET /v1/integrations/24online/device-trust/devices?subscriberId=student123&limit=200
GET /v1/integrations/24online/device-trust/devices/{deviceId}
```

**Result-only response illustration**:

```json
{
  "device_id":"app-a-guid",
  "subscriber_id":"student123",
  "user_group":"STUDENT",
  "identity_category":"INTERNAL",
  "posture_status":"NON_COMPLIANT",
  "score":60,
  "reasons":"FIREWALL:FAIL",
  "assessment_id":"uuid",
  "policy_version":3,
  "collected_at":"2026-10-23T10:00:00Z",
  "valid_until":"2026-10-23T10:10:00Z",
  "enrollment_status":"ACTIVE"
}
```

No result contains network role, VLAN, ACL, bandwidth, quarantine instruction, Access-Accept/Reject, RADIUS CoA or disconnect flags. 24online must interpret the result as it sees fit. When stale, return `posture_status=UNKNOWN`, not previous `COMPLIANT`.

### Agent → DeviceTrust

```http
POST /v1/agent/app-link/sessions/{sessionId}/claim
POST /v1/agent/app-link/sessions/{sessionId}/activate
POST /v1/agent/device-trust/assessments
X-Device-Token: per-device-token
Content-Type: application/json
{"assessmentId":"uuid","deviceId":"app-device-id","collectedAt":"2026-10-23T10:00:00Z","checks":[{"code":"FIREWALL","outcome":"PASS"},{"code":"DISK_ENCRYPTION","outcome":"FAIL"}]}
```

Response is compliance data and remediation. Add `GET /v1/agent/device-trust/devices/{id}/current` and explanatory remediation view. Do not expose another subscriber's device through token substitution.

### 24online certificate integration — separate OWNER

Obtain 24online VPN certificate API reference and design agent-facing certificate enrollment UX with 24online developers. DeviceTrust **must not create any** `/certificates/csr`, `/certificates/revoke`, `/certificate-renew` endpoint or signer. Document the external 24online client responsibilities and platform installation hand-off instead. The initial PoC can use an externally issued test certificate from 24online if the certificate API is not ready; do not claim automated production certificate provisioning.

## 7. NATIVE AGENT DEVELOPMENT REQUIREMENTS

Create real application projects when SDKs/credentials are available:

**Android (Kotlin):** verified `android:autoVerify` App Link, `assetlinks.json` on controlled HTTPS domain, enrolled device key via Keystore, event handler for one-time enrollment URL, secure local per-device token, platform-permitted posture APIs, signed background updates, rescan/remediation UI, app-link fallback to Play Store and new enrollment session after install. Account for Android Wi-Fi configuration/security restrictions and managed vs unmanaged devices. No silent bypass of user consent.

**iOS/iPadOS (Swift):** Associated Domains entitlement, `apple-app-site-association`, Universal Link handling and fallback, app key in Keychain/Secure Enclave when possible, explicit permitted device checks (limited on unmanaged iOS), secure updates, remediation UI. Recognize that app store/safari/iOS can limit automatic launch, device inspection and profile installation; no claims of total posture telemetry without enterprise management integration.

**Windows:** signed installer, registered custom URL/protocol handler or approved portal handoff, encrypted key/token store, suitable Windows Defender/firewall/update/encryption evidence, service-level collector where needed, signed updates and consent where applicable.

**macOS:** notarized/signed app, Universal Link or URL-scheme registration, Keychain, security privacy permissions and approved managed profiles where needed; do not bypass platform protections.

**Linux:** packaging and signature strategy (deb/rpm/appimage as appropriate), desktop URL protocol, correct distro-specific firewall/update/encryption detection, root helper only when approved, clear unsupported signal reporting.

Common: one stable device ID, distinct device key, authenticated transport, no Sidecar tenant secret, stale evidence handling, mandatory check state, license and OS compatibility matrix, diagnostics collection with privacy controls. The separate 24online VPN module owns certificate issuance and maintenance for both Wi-Fi and VPN; agents should only use its approved download/install path.

## 8. PRODUCT ADMINISTRATION AND UX

Keep product-operator administration for creating/rotating tenant credentials. Tenant human login screens and policy-center labyrinth should be removed from the **new primary workflow** after compatibility migration. Make a simple DeviceTrust interface with:

- 24online installation registry + tenant-secret rotation and last-used status (raw secrets never redisplayed);
- devices by tenant, subscriber, group and platform;
- latest `COMPLIANT/NON_COMPLIANT/UNKNOWN` with freshness, check failures, remediation, policy version;
- one simple check-definition policy editor (enabled checks, mandatory, per-OS applicability, penalty, freshness, threshold, remediation), version/diff and an explicit preview/simulation mode;
- assessment history as audit-only; device de-enrollment state;
- health of tenant API, agent last-seen time, failure/error metrics and audit logs.

Do not render network enforcement actions or certificates administration buttons in DeviceTrust UI. Certificate status could be shown read-only *only if supplied by 24online under a documented read API*.

## 9. CLOUD AND ON-PREM DEPLOYMENT

One service artifact / Docker image, identical business rules across targets. Environment-specific overrides for Postgres/RabbitMQ, external HTTPS base URL, verified app association domain, TLS certs, secret manager, tenant-key store, backups and retention. Cloud needs tenant isolation and scale-out; on-prem needs private networking, outbound sync/poll options, local health and upgrade/backup runbooks.

Create `Dockerfile`, `compose.dev.yaml`, production compose/Helm templates *only if runnable and tested*. The current `docker-compose.yml` starts supporting services only; do not claim it is a full app deployment. Specify readiness, startup migration strategy, failover and DB constraints. App-link domains need publicly verifiable association files even when the backend is privately hosted; use appropriate domain routing, never make an arbitrary `.local` app link.

24online should cache the last pulled posture with its own expiration/recheck strategy; its AAAs remain direct to Wi-Fi controllers and VPN. DeviceTrust has no push into live NAS sessions.

## 10. SECURITY, MIGRATION AND TEST PLAN

Implement or document:

- Clear separate principals: product operator, 24online machine tenant, device-agent identity.
- Tenant secret rotation/revoke, no plaintext secret persistence, hash verification and no unverified tenant header.
- Anti-replay launch session, ticket hashing, proof-of-possession, exact agent-key approval, portal session binding, ticket cancellation, expiry, 429s and brute-force controls.
- Data minimization and opt-in transparency for posture evidence, GDPR/Indian institutional privacy alignment based on customer security policy; audit data retention and deletion workflows.
- Correct WebFlux/blocking JDBC scheduling via existing `BlockingDb`; avoid blocking event loops.
- Flyway forward migration only. Preserve V029 and V030 history; V031+ new schema; plan staged cutover, backfill only verified 24online bindings, dual-read (not dual-enforcement), shadow comparison, rollback.
- Test SQL with real PostgreSQL (Testcontainers if possible), Flyway on both new and upgraded schemas, role-based and tenant-scoped API tests, assessment concurrency, idempotency, stale checks, not-supported OS checks, 24online tenant secret leakage, and post-de-enrollment invalidation.
- Do not treat native-agent JSON alone as tamperproof. Add signed/attested telemetry or MDM evidence as appropriate.
- Rotate/default-disable legacy seeded admin credentials via safe bootstrap and new migration/process. Keep secrets from logs and project archives.

## 11. ACCEPTANCE MATRIX (IIT JODHPUR)

The PoC should demonstrate, for agreed device/OS versions:

1. A student/faculty/guest logs into 24online (no Sidecar tenant login), taps portal onboarding and launches installed agent; non-installed app routes to store/installer, then portal generates NEW session.
2. Agent claim is bound to exactly the verified 24online username, group, guest/internal category and device; replay, swapped keys and cross-tenant approvals fail.
3. Current posture triggers `COMPLIANT/NON_COMPLIANT/UNKNOWN` with explainable score; remediation and fresh rescan restore correct score immediately, regardless of old fail history.
4. 24online reads posture through authenticated tenant API; no RADIUS API, VLAN/ACL/bandwidth field or disconnect is produced by DeviceTrust.
5. 24online AAA, using its separately implemented logic, applies user-group network access, guest limitations and any quarantine decision. Sidecar cannot grant or remove access.
6. The existing 24online certificate service issues/maintains the client certificate; 24online AAA validates Wi-Fi EAP-TLS; 24online in-house VPN validates the agreed certificate. Verify same physical certificate/private key on each supported OS rather than assume compatibility.
7. 24online alone handles billing, accounting, revocation and Wi-Fi/VPN session termination; DeviceTrust only reports compliance and status.
8. Device removal causes current posture `UNKNOWN`/`DE_ENROLLED`, and any certificate/access revocation is done separately by 24online.
9. Cloud and on-prem settings behave consistently; private 24online can retrieve tenant-specific results securely.
10. Assess and publish actual OS support and limitation matrix; unsupported checks cannot silently pass.

Acceptance is only achieved when demonstrated against the real 24online AAA + VPN + Wi-Fi setup; in-memory mocks prove contract behavior only. The earlier mid-December 2026 IIT Jodhpur target should be scoped to validated PoC features and not treated as a promise of full five-OS production rollout.

## 12. ORDER OF IMPLEMENTATION AND REQUIRED OUTPUT

**Phase 0:** Review repository, `mvn clean verify`, map classes/endpoints/SQL/test dependencies; create `CODE_REVIEW.md`. Fix baseline compilation and migration errors before major refactor.

**Phase 1:** Formalize the DeviceTrust branding/artifact, security boundary, legacy endpoint deprecation and operator-only admin. Remove runtime NAC outbound/network-policy components and certificate-authority plans; leave historical executed migrations untouched.

**Phase 2:** Harden tenant-machine credential provisioning and one-time app-link enrollment with agent-key confirmation, strict tenant/device ownership, replay/idempotency, rate-limit and audit; improve portal sample and app-association documentation.

**Phase 3:** Finish the simplified policy editor/storage, per-OS applicability and current-only assessment ingest pipeline; implement complete integration tests, fail-safe expiry and live migration away from legacy policy UI/score. Use V031+ Flyway changes.

**Phase 4:** Implement read-only posture API and 24online server client SDK, real portal sample and authenticated pull/reconciliation (posture only). No AAA enforcement logic here.

**Phase 5:** Native Android/iOS/Windows/macOS/Linux agents per platform where SDK access permits; supported security signals, UX, key safety and signed releases. Integrate certificate download/install *only via 24online's pre-existing certificate APIs, when documented*.

**Phase 6:** Cloud/on-prem deployment automation, security hardening, observability, historical migration and rollback, UAT scripts and performance tests. Test actual 24online certificate Wi-Fi/VPN behavior in its separate source/environment.

For every phase deliver: files changed, code and tests, exact commands and results, migration upgrade strategy, OpenAPI diff, failed/missing dependencies, current implementation status, next actions. Never present generated stubs or uncompiled projects as complete. Do not ask for unnecessary clarification when code can be written with safe interfaces and clearly documented external dependencies.

## 13. DEFINITION OF DONE / STRICT NEGATIVE CHECKS

At release:

- A static and runtime check finds **no active** DeviceTrust endpoint or worker that sends/receives RADIUS, CoA, Disconnect, VLAN, ACL, bandwidth, `QUARANTINE`/`BLOCK` network policy instructions, certificate CSR sign/revoke/renew, or VPN authentication. Historical database/docs exceptions should be labeled legacy.
- Only 24online machine tenant creates portal enrollment context. Agents do not have a tenant secret or tenant-user login. QR/setup-key APIs are gone or return HTTP 410.
- Latest assessment determined solely by fresh, current, valid device snapshot and current published tenant posture policy. No previous `currentScore` contributes. History is immutable and informational.
- Expired, missing, unconfigured, de-enrolled and unsupported critical evidence never yields an authoritative `COMPLIANT` state. Every API enforces tenant ownership.
- Certificate generation/maintenance, Wi-Fi authentication/VPN access, roles/VLAN/ACL/bandwidth/billing and disconnect/CoA stay in **24online**, confirmed by contract tests and deployment design.
- All tests and migrations actually pass on supported toolchains; clearly enumerate anything not verified. Product brand and docs consistently say **24online DeviceTrust**.

**Begin by inspecting the code now. Make changes, run tests, produce files and an implementation report. Do not stop after writing a plan.**
