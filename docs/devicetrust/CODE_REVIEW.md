# Repository review — 26 October 2026

## Actual starting point

The three NEW_UPDATE documents are requirements, not evidence of code in this checkout. This repository starts with 293 Java production files, 65 Java test files, PostgreSQL migrations V001–V028, a Thymeleaf operator/tenant UI and an Electron desktop agent. There is no onboarding package, DeviceTrust V3 package, V029/V030/V031, Flutter lib directory, or supplied updated ZIP. Do not apply migrations invented from the other archive or claim that archive was reviewed.

Existing uncommitted edits to pom.xml, buttons.css, dt-crud.js, tenants.js, layout.html, tenants.html and validation.js belong to the user and must be preserved.

## Dependencies and execution

```mermaid
flowchart LR
  UI[Thymeleaf operator / legacy tenant UI] --> JWT[JWT cookies + role checks]
  JWT --> Services[Legacy services / rule graph]
  Agent[Electron setup-key agent] --> Enrollment[Enrollment and device credentials]
  Agent --> Ingest[Posture ingestion]
  Ingest --> Rabbit[RabbitMQ]
  Rabbit --> Workflow[Workflow orchestration / incremental scoring]
  Services --> JDBC[JDBC via BlockingDb]
  Enrollment --> JDBC
  Workflow --> JDBC
  JDBC --> DB[(PostgreSQL / Flyway V001–V028)]
```

pom.xml targets Java 25 and Spring Boot 4.1.2 (a pre-existing local change), WebFlux, JDBC, Flyway 12.0.3, AMQP, JWT and springdoc. Keep Java package com.e24online.mdm for upgrades. BlockingDb schedules JDBC on a dedicated scheduler with admission limits. ManualFlywayConfig runs migrations on startup. Jackson 3 is used; do not import Jackson 2 databind APIs.

## Starting endpoint inventory

An exact source mapping inventory accompanies this review in ENDPOINT_BASELINE.txt. /v1 is the configured API prefix. AuthController handles /auth login, refresh, logout, password changes and current operator. TenantAdminController manages tenant registry, API keys, subscriptions and plans. UserAdminController manages human users. AgentEnrollmentController exposes setup-key/QR claims; DeviceEnrollmentController issues setup keys, lists enrollments, de-enrolls and rotates device tokens. AgentController accepts legacy posture and decision acknowledgements. Devices, evaluations, policies, reports, operations, catalog, lifecycle and lookup controllers expose the old rule graph and reporting. UiController supplies the corresponding HTML pages. These are legacy interfaces, not V3 compliance.

## Risks and required cutover

* TrustScoreCalculator starts from the previous score. New V3 scoring must be independent and start at 100 for each snapshot.
* Agent routes are permitAll at the security router and rely on service credentials. New machine routes must authenticate each request in code, independently of operator cookies.
* Setup-key claims and human tenant identity are active, contradicting the requested portal-only enrollment. Default-disable legacy routes with an explicit compatibility flag; setup-key and QR routes must return 410.
* V010 installs a known admin password. A forward migration must disable only known inherited seed hashes and revoke refresh tokens; provide deliberate local bootstrap for an operator. Never edit V001–V028.
* Existing tenant API keys lack the requested scoped rotation/expiry model. Add separate KDF-protected machine credentials and lifecycle audit, with no raw-secret reads.
* Legacy policy tables, score history, subscriptions, reporting and Electron code remain for archival compatibility. They cannot supply authoritative V3 assessments or network instructions.
* Device token authentication alone is insufficient evidence integrity. Add device-key signatures and explain that signatures do not establish endpoint integrity or hardware attestation.
* The source contains no NAC outbound integration or PKI module to remove. The proprietary 24online portal, AAA and VPN sources and certificate API are absent.

## Baseline verification

Found JDK 25 at C:/Program Files/Eclipse Adoptium/jdk-25.0.4.101-hotspot and Maven 3.9.9. PATH initially points at Java 8. Baseline command: set JAVA_HOME to that JDK, then `mvn clean verify -Dskip.installnodenpm=true -Dskip.npm=true` (quote -D arguments in PowerShell). Production and test compilation succeeded. The running test result and final build outcomes are recorded in IMPLEMENTATION_STATUS.md after completion. The first invocation failed due to unquoted PowerShell -D argument parsing and was corrected.

Docker CLI exists but its daemon is unavailable. PostgreSQL binaries are installed; use an isolated disposable cluster for migration/integration testing, never an existing customer database. Flutter/Dart were absent from PATH; SDK setup is being attempted in ignored tmp/. Apple and Android SDKs, signing identities, physical test devices and the proprietary 24online environment have not been supplied.
