# Integration contract V1

These APIs belong to DeviceTrust, not to the proprietary 24online product. The generated [OpenAPI export](../openapi/devicetrust-openapi.json) is produced from a running application by the real HTTP contract suite. Legacy API snapshots in docs/openapi remain archived references. The new SDK is `com.e24online.mdm.integration.DeviceTrustClient`; it is for the 24online server only.

All machine endpoints require `X-Tenant-Id` and `X-Tenant-Secret` on every call over HTTPS. Operator cookies cannot substitute for them. Never place tenant credentials in a link, app bundle, browser script or downloadable configuration. All device endpoints require `X-Device-Token` after activation.

| Owner | Method/path under /v1 | Purpose |
|---|---|---|
| 24online | POST /integrations/24online/onboarding-sessions | Create verified subscriber/group/guest context |
| 24online | GET /integrations/24online/onboarding-sessions/{id} | View state, label, exact key fingerprint |
| 24online | POST .../{id}/approve | Confirm portalSessionRef + keyFingerprint |
| 24online | POST .../{id}/cancel | Cancel before activation |
| App | POST /agent/app-link/sessions/{id}/claim | launchTicket, publicKeySpki, agentId, platform, deviceLabel, deviceFingerprint |
| App | POST /agent/app-link/sessions/{id}/activate | launchTicket + challengeSignature |
| App | GET /agent/device-trust/devices/{id}/policy | Current server policy/applicability/version |
| App | POST /agent/device-trust/assessments | Signed complete current snapshot |
| App | GET /agent/device-trust/devices/{id}/current | Current authoritative server result |
| 24online | GET /integrations/24online/device-trust/policy | Published tenant policy |
| 24online | PUT /integrations/24online/device-trust/policy | Publish with expectedVersion optimistic concurrency |
| 24online | GET /integrations/24online/device-trust/devices | subscriberId, limit (1–200), after device-ID cursor |
| 24online | GET .../devices/{id} | Latest facts, read-time freshness enforced |
| 24online | GET .../devices/{id}/history | Audit-only snapshots; limit and before UTC epoch milliseconds |
| 24online | POST .../devices/{id}/de-enroll | Invalidate posture and revoke device token only |
| Operator | /admin/devicetrust/installations | Registry, credentials, policy, devices and audit |
| Operator | POST /admin/devicetrust/preview | Evaluate supplied policy/evidence without persisting |

Policy check fields are `code`, `penalty` (0–100), `mandatory`, `enabled`, `platforms` and `remediation`. Every field matters: `enabled` defaults to false when omitted, so callers must send it explicitly. Platforms: WINDOWS, MACOS, LINUX, ANDROID, IOS. Check codes are unique uppercase identifiers. Publication body also requires expectedVersion (0 for first publication), passScore and maxAgeSeconds (30–86400). Empty/non-applicable policies return UNKNOWN, never pass.

The original sample assessment omitted policyVersion and proof. This implementation requires both for integrity and policy freshness. Read policy before each check. Send `X-Device-Signature` with base64 Ed25519 signature of the UTF-8 string below. No trailing newline. Timestamp is UTC Unix milliseconds, not locale text. Sort checks lexicographically by code and include every submitted check, separated by one newline.

```text
24online-devicetrust-assessment-v1
{tenantId}
{deviceId}
{assessmentId}
{policyVersion}
{collectedAtEpochMilliseconds}
{CODE:OUTCOME}
{CODE:OUTCOME}
```

Body fields: assessmentId UUID, deviceId string, policyVersion integer, collectedAt ISO UTC timestamp, checks array of code/outcome. Outcome is PASS, FAIL, UNKNOWN or NOT_SUPPORTED. Duplicate check codes, even identical duplicates, are rejected. Agent key fingerprint is SHA-256 lowercase hex of canonical DER Ed25519 SubjectPublicKeyInfo (44 bytes). Activation signs `24online-sidecar-activate-v1:{tenant}:{sessionId}:{challenge}`.

Activation returns camelCase `enrollmentNo`, `deviceToken`, `deviceTokenExpiresAt`. Claims return snake_case `activation_challenge` and `key_fingerprint`. Current responses use snake_case `posture_status`, nullable `score`, `reasons`, `findings`, `policy_version`, capture/assessment/expiry timestamps, subscriber/group/category/platform/label and enrollment status. Only COMPLIANT, NON_COMPLIANT and UNKNOWN are authoritative. Device credentials expire after the configured existing token TTL (default seven days); renewal requires fresh portal enrollment in this release. Do not misrepresent that limitation as indefinite background enrollment.

Errors use structured HTTP status and stable code in message: INVALID_TENANT_CREDENTIAL/INVALID_DEVICE_PROOF/INVALID_ASSESSMENT_SIGNATURE (401), NOT_FOUND (404), replay/order/state/policy conflicts (409), SESSION_EXPIRED (410), SESSION_RETRY_LIMIT (429). Invalid bodies are 400. Clients should show safe summaries, never raw HTTP bodies or credentials. Claim/activation responses are one-time: after a lost activation response obtain a new portal enrollment rather than pretending the old credential was recovered.

The requested `24onlineverify://` is not a legal URI scheme (RFC 3986 requires an alphabetic first character). The implemented desktop wrapper is **onlineverify://launch?url={encoded verified HTTPS link}**. Strict host/path/UUID/parameter validation applies to the embedded link. Mobile uses HTTPS App/Universal Links.

No API returns network access decisions or executes certificate operations. Treat latest results as facts and retain their valid_until when caching. 24online must independently handle all subscriber entitlements and network actions. The existing 24online VPN certificate API is absent; the app offers guidance/portal handoff only.
