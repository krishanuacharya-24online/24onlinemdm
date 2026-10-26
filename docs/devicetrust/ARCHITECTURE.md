# 24online DeviceTrust

DeviceTrust is a device enrollment, current posture assessment and compliance reporting sidecar. The proprietary 24online software remains responsible for subscriber authentication, network/AAA decisions, billing, certificates, Wi-Fi and VPN. No 24online source or private certificate API was supplied or modified.

```mermaid
sequenceDiagram
  participant User as Subscriber
  participant Portal as Authenticated 24online portal
  participant DT as DeviceTrust
  participant App as 24online Verify
  User->>Portal: Sign in through existing subscriber flow
  Portal->>DT: Machine-authenticated onboarding session
  DT-->>Portal: Single-use HTTPS link (5 minutes)
  User->>App: Open verified link
  App->>DT: Claim with Ed25519 SPKI public key
  DT-->>App: Key fingerprint and activation challenge
  Portal->>DT: Read claim under same installation
  User->>Portal: Explicitly confirm exact fingerprint
  Portal->>DT: Approve fingerprint + bound portal session
  App->>DT: Sign activation challenge
  DT-->>App: Device-bound token, returned once
  App->>DT: Read current published policy
  App->>DT: Signed complete fresh assessment
  DT-->>App: Compliance status, score, findings and remediation
  Portal->>DT: Pull tenant/subscriber compliance facts
  User->>Portal: Continue institution onboarding
```

## Storage and consistency

New migrations start at V032 because this checkout ends at V028. The V029–V031 files described in NEW_UPDATE refer to a missing archive. This is a separate migration lineage, not a drop-in upgrade of an installation of that archive. Compare schemas and migration history before combining branches. No historical migration was rewritten.

Existing tenant_master and device_enrollment records remain. APP_LINK enrollments have nullable legacy owner_user_id and a verified devicetrust_device_binding instead of a duplicate subscriber directory. Historical setup-key devices are never automatically assigned a subscriber. Enrollment and device credential issuance are atomic with one-time session activation. Ticket hashes alone are stored; every claim/activation charges a persistent retry budget before its transaction, so rejected proofs cannot undo the budget. Sessions allow at most ten attempts. Failed activation retries do not issue duplicate device credentials.

An installation row lock serializes policy publication; shared installation locks let different devices assess concurrently while preventing a publication race. An enrollment row lock serializes assessments and de-enrollment. Immutable assessment history is distinct from the current pointer. Duplicate assessment IDs are rejected; timestamps must strictly increase. Future evidence beyond 30 seconds is rejected, so it cannot pin the current pointer into the future. History contributes no score.

Each configured applicable check is evaluated once from a new score of 100. Mandatory explicit FAIL makes NON_COMPLIANT regardless of threshold. Unavailable or unsupported configured evidence makes UNKNOWN, even when optional (a deliberately conservative policy). No applicable checks means UNKNOWN. Policy platform applicability is server-owned. Read-time expiry, changed policy version and de-enrollment force UNKNOWN with no current score. History retains its original facts.

## Authentication and threading

Product operator JWT cookies configure installation registry and policy. Operator routes enforce PRODUCT_ADMIN at routing and method levels and retain CSRF on state-changing admin APIs. Operator JWT signing secret is mandatory; known seed admin hashes are disabled and refresh tokens revoked in V033. Cookies default to Secure; localhost tests explicitly opt out.

Machine credentials are public UUID + 256-bit random secret. Only bcrypt(12) hashes are stored; each request checks installation, credential validity and required scope. Issuance, bounded grace rotation, expiry, revocation and metadata reads are separate from old API keys. Secrets appear only in the issuance response. Credential scopes are fixed to onboarding, policy, reporting and lifecycle in this release.

Agent tokens are hashed in the existing device credential table and bound to one active enrollment and installation. Assessments also require the approved device key's signature. A signature establishes key possession and payload integrity, not that an endpoint is uncompromised or hardware-attested. Platform attestation/managed independent evidence remains a release dependency for hostile-device assurance.

BlockingDb offloads new JDBC, signature and KDF work to the dedicated bounded scheduler. V3 operations and audit use PostgreSQL transactions synchronously; RabbitMQ is not required for correctness. Retained legacy audit messages can still use RabbitMQ. Disable listeners when RabbitMQ is absent. Legacy posture and policy consumers are disabled with the legacy feature flag.

Budgets are bounded per-peer (180/minute) and per-tenant header (600/minute) per application instance. Do not trust forwarded IP headers from arbitrary clients. A shared ingress limiter and trusted proxy configuration are required for multi-instance deployments. Tenant-header limiting is abuse protection, not authentication; credentials are always verified.

## Legacy cutover

Default `DEVICETRUST_LEGACY_ENABLED=false` retires old /v1 routes with HTTP 410 and redirects old UI routes to /ui/devicetrust. Setup-key/QR claim/issue routes return 410 even in compatibility mode. Existing old services, tables and Electron app are retained as legacy; their scores and decision fields never enter the new integration responses. Do not turn compatibility mode on in a new production deployment. Existing queued legacy work should be drained/backed up under a maintenance plan, not silently replayed into V3.

## Privacy and external handoffs

Evidence is minimized to check outcomes, capture time, approved key, platform and policy. Original snapshots/findings and immutable policy versions support explanations. Tenant audit records contain identifiers/events, never ticket/token/secret values. HTTP codec payload logging is disabled; ingress must redact tenant/device headers and `/onboard/` queries. Define customer retention/deletion procedures before production; automatic retention/export erasure jobs are not implemented here.

Verify stores an exportable software Ed25519 seed inside OS secure storage. Non-exportable hardware keys, device attestation, signed update distribution, app store approvals and physical-device tests remain open. Local token reset only removes this app's credential; only authenticated 24online can de-enroll a server device. Certificates and network access are never modified by either reset or posture evaluation.
