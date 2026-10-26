# 24online DeviceTrust — Project Update, Gap Review, and Validation

**Date:** 23 October 2026  
**Source reviewed:** `mdmsidecar_24online_app_link_v2_pilot.zip`, with the original `mdmsidecar.zip` and earlier prompt/report supplied in the conversation.  
**New product name:** **24online DeviceTrust**.  
**Release level:** **Source-level integration pilot / refactor**, not a tested end-to-end production-ready product.

## Product boundary (final)

**DeviceTrust owns:** 24online machine tenants (tenant ID/secret API), device enrollment through verified app links, mapping devices to 24online subscriber/group/guest identity, device posture collection and current-only scoring, remediation, and tenant-scoped posture status reporting (`COMPLIANT`, `NON_COMPLIANT`, `UNKNOWN`). Cloud and on-prem target one codebase.

**24online owns:** subscriber authentication, RADIUS/AAA, billing/accounting, Wi-Fi and VPN authentication, user-group/network policies, VLAN, ACL, bandwidth, captive portal access rights, CoA/disconnect, and **existing VPN certificate issuance/renewal/revocation**. Sidecar contains NO active network enforcement integrations or certificate authority.

## Code and repository changes delivered

| Area | Change | Evidence |
|---|---|---|
| Name | Project root, Maven artifact and display branding updated to 24online DeviceTrust | `pom.xml`, `README.md`, `templates/layout.html`, `templates/login.html` |
| Historical schema | Kept older V029/V030 migrations unchanged for Flyway upgrades | `src/main/resources/db/migration/` |
| New schema | Added V031 independent reporting tables, app-link identity/group fields and audit history | `V031__devicetrust_compliance_reporting.sql` |
| New policy | Pure current-snapshot evaluator with `COMPLIANT`, `NON_COMPLIANT`, `UNKNOWN` | `devicetrust/CurrentComplianceEvaluator.java` |
| 24online policy admin | Tenant machine only: configure checks, penalty, mandatory flag, threshold/freshness | `devicetrust/ComplianceReportingService.java`, `DeviceTrustIntegrationController.java` |
| Device assessments | Device token check and submitted current snapshot, async-blocking boundary preserved | `devicetrust/DeviceTrustAgentController.java` |
| Results | Per-device/subscriber result reads, read-time expiry => UNKNOWN, bounded pagination | `devicetrust/ComplianceReportingService.java` |
| Registration | Automatic subscriber-to-device/group/guest binding when app-link activation completes | `onboarding/AppLinkEnrollmentService.java`, V031 |
| De-enrollment | 24online machine can request device registration de-enrollment; no network/PKI action | `DeviceTrustIntegrationController.java`, `EnrollmentManagementService.java` |
| Removed components | Old NAC dispatcher, admin controller, policy outbox usage, policy pull, network-oriented mapper; old app-link network decision endpoint | Removed `nac/*.java`, `onboarding/NacPolicyPullController.java`, `onboarding/AppLinkDeviceController.java` |
| Legacy V2 policy | Removed network action-based policy V2 Java class, replaced with compliant/noncompliant/unknown engine | `devicetrust/CurrentComplianceEvaluator.java` |
| Security routes | Allow 24online machine integration paths to reach endpoints; each endpoint checks credentials | `config/SecurityConfig.java`, `TenantMachineAuth.java` |
| Setup keys/QR | Not used by new flow; old claims remain HTTP 410 | `AgentEnrollmentController.java`, `DeviceEnrollmentController.java` (inherited) |
| Deliverable docs | New architecture, status, API example, agent deliverable specs and Codex prompt | `docs/devicetrust/`, `examples/`, `agents/` |

## Actual validation

- **PASS:** `javac` compiled the pure `CurrentComplianceEvaluator` and standalone `ComplianceSmoke.java` on the installed JDK 21.
- **PASS:** Ran the smoke program for current failed assessment, remediation returning to 100, missing evidence `UNKNOWN` and stale evidence `UNKNOWN`.
- **PASS (static):** Removed direct references to `NacPolicyService`, old `NacDecisionMapper`, old network-policy dispatcher and the old network `CurrentPosturePolicy` from active Java sources/tests.
- **PASS (static):** No new module endpoints return VLAN, ACL, bandwidth, CoA or Disconnect parameters and no certificate CA or signer was introduced.
- **NOT VERIFIED:** Full Spring application compilation/tests (`mvn clean verify`), because the available toolchain has JDK 21 and does not have Maven; project targets JDK 25.
- **NOT VERIFIED:** Real PostgreSQL migration/application boot, RabbitMQ processing, agent builds, actual 24online machine-tenant integration, 24online AAA/VPN/Wi-Fi live testing, app store links, domain association files, PKI/certificate reuse or cloud/on-prem HA.

## Significant open work — do not mistake this ZIP for a finished project

1. **Native agent code is absent from the uploaded repository.** Android, iOS/iPadOS, Windows, macOS and Linux app projects still need real implementation, signing, distribution and supported-evidence design; the ZIP contains specs only.
2. **Actual 24online source and its VPN certificate API are absent.** No modification to its RADIUS, portal, Wi-Fi/VPN policy, certificate code or live authorization has been made here. Must agree and test certificate download/install and same-certificate Wi-Fi/VPN behavior separately with 24online.
3. **Legacy product administration/policy UI and old MDM evaluation services remain.** They are NOT authoritative V3 device compliance. Complete staged retirement and migration before production. Old setup key creation code is still compiled but exposed endpoints return HTTP 410.
4. **Current device-reported evidence requires stronger integrity.** Per-device token binds reports to enrollment but is not sufficient against a compromised device/modified agent. Add platform attestation, signed clients, managed endpoint integration and independent evidence as required by institution security policy.
5. **Tenant machine credential issuance hardening** (scopes, rotation overlap, explicit expiry, audit and mTLS options), input limits, API idempotency and rate limiting need production validation.
6. **Known seed admin password in inherited migration V010.** Production operator credentials must be rotated/bootstrapped securely; never rewrite an applied migration.
7. **Deployment** currently includes only infrastructure Docker Compose, not a validated complete cloud/on-prem application image and HA setup.
8. **Policy storage and check support** need per-OS applicability, precise remediation text, signed evidence and a formal management UI. Historical score graph remains legacy but cannot become authoritative V3.

## Acceptance target

Treat this package as the starting branch for **24online DeviceTrust**, not a complete release. The Codex master prompt provides a staged plan and success matrix for device enrollment, current posture scoring, guest/institutional binding, agent integration, 24online read-only compliance reporting, independent existing 24online certificate handling, platform verification, security and deployment. No network enforcement code should be added to DeviceTrust.
