# Deployment and upgrade runbook

## Validated artifact

The packaged Java application is `target/24onlinemdm.jar`; the Maven coordinate is now com.e24online:24online-devicetrust. The historical JAR filename and Java packages are retained for deployment compatibility. Use Java 25. V3 enrollment/compliance/audit are synchronous PostgreSQL transactions. PostgreSQL 18.1 was used for the disposable local validation. RabbitMQ remains optional for legacy audit publishing; disable its listeners when absent.

No Docker image, production compose or Helm chart was validated because the installed Docker daemon is unavailable. Existing docker-compose.yml is infrastructure-only. Do not mistake it for the full deployed application. A future image must be built and smoke-tested before claiming support.

## Current local pilot

The user requested Wi-Fi IP configuration for now. See [LOCAL_WIFI_PILOT.md](LOCAL_WIFI_PILOT.md) for 192.168.254.246:8080 and the explicit debug-only transport exception. The instructions below describe the HTTPS release path.

## First installation

1. Provision a dedicated PostgreSQL database, migration privileges and protected credentials. Configure `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME`, `SPRING_DATASOURCE_PASSWORD`. Follow organizational TLS/backup requirements. Application migrations run at startup through ManualFlywayConfig; serialize initial rollout and use a separate migration identity where required.
2. Supply a unique random `SECURITY_JWT_SECRET` of at least 32 bytes through the deployment secret manager. The former known default is no longer accepted through fallback configuration.
3. Set `DEVICETRUST_BOOTSTRAP_USERNAME` and `DEVICETRUST_BOOTSTRAP_PASSWORD` for the first startup only (16–64 characters, high entropy). Never commit or print them. Bootstrap creates a PRODUCT_ADMIN or reactivates an inherited seeded operator disabled specifically by V033. It cannot reset an already active account. Remove these variables immediately after verified operator login. Bootstrap requires restarting only for installation, not normal operation.
4. Configure `DEVICETRUST_PUBLIC_ORIGIN` to the actual owned HTTPS origin used by verified app links. Blank disables new session creation with 503. No placeholder production host is configured. Terminate TLS at a controlled ingress and restrict direct service access. Preserve host/scheme with trusted proxy rules; do not trust arbitrary forwarded headers. Keep operator cookies Secure (default). `SECURITY_COOKIES_SECURE=false` is only for isolated localhost testing.
5. Set `DEVICETRUST_LEGACY_ENABLED=false` (default), `MDM_REFERENCE_SYNC_ENABLED=false` (default), `RABBITMQ_LISTENER_AUTO_STARTUP=false` if RabbitMQ is absent, `TRACING_ENABLED=false` if no collector. Use INFO logs; do not enable HTTP/JDBC body/header logging.
6. Start `java -jar target/24onlinemdm.jar`. Check `/actuator/health/liveness` and `/actuator/health/readiness`. Existing readiness includes database and may include retained Rabbit health; configure broker health according to the deployed audit transport rather than ignoring failed dependencies. Protect all remaining actuator and OpenAPI routes with operator authentication and management CIDRs.
7. Sign in at `/login`, use `/ui/devicetrust`, register each real 24online installation, issue a machine credential once, transfer it via a secret manager, and publish its platform-specific checks. Existing installation records can be selected without inventing new subscriber accounts.
8. Configure signed Verify apps and association files on the actual owned link host; verify Android/iOS association independently. Until distribution is configured, the fallback page tells the user to obtain the institution's signed application and then a new portal session.

## Cloud and on-premises

Use identical artifact and policy logic. Cloud installations must have isolated tenant secrets and an ingress request limiter shared across replicas. On-premises deployments need routable TLS/DNS for agents and the institution's portal server; 24online can pull facts over a private network. The app association host must remain publicly verifiable even if the API origin is private. Configure Verify's API and link host separately. No public push token or live network enforcement callback is required.

Application rows/constraints enforce latest snapshot and tenant isolation across replicas. The in-process rate budgets are per instance; they are not a distributed limiter. Define connection pool/admission limits, backup/restore drills, database HA, rolling migration order, policy retention and audit export policies before production. A hostile endpoint can still forge its own security state with its software key; deploy hardware attestation or trusted managed evidence for higher assurance.

## Existing installation upgrade

Back up the complete database and applied Flyway checksums before maintenance. This branch is for the supplied V001–V028 lineage. If an installation already has V029–V031 from the missing updated archive, STOP the merge and compare its schema and code; V032 here does not pretend that separate lineage is identical.

Apply V032–V034 forward. V033 deactivates only the known inherited seed admin hashes and revokes those users' refresh tokens. Already rotated operators are preserved. Use the explicit bootstrap procedure to restore a disabled seed operator with a newly generated password. Existing tenant API keys, historical score graphs and devices remain stored, but are not V3 credentials or verified subscriber bindings. No subscriber association is backfilled without a fresh portal proof flow.

Move 24online integrations to the new machine API and confirm tenant/subscriber test cases. Old setup-key/QR APIs are permanently retired with 410. Keep the old Electron agent archived. Legacy endpoint compatibility is a temporary maintenance mode only; it does not change the authoritative V3 result source. Retain old audit/score data for the customer's approved retention period.

Rollback means restore the pre-upgrade backup and the previous application during maintenance, or deploy a compatible application with additive tables retained. Never delete Flyway history or edit applied migration files. Merely re-enabling legacy routes does not undo credential invalidation or establish verified bindings.

## Repeatable local checks

Use a disposable database, not an existing customer DB. `tools/devicetrust/run-integration.ps1` launches a hidden temporary backend with random in-memory operator/JWT secrets and stops it in finally. The current test defaults use a manually initialized cluster on 127.0.0.1:55438. The test script registers fixture tenants and exports the new OpenAPI contract; it is intentionally mutating within that disposable database.

Set `DEVICETRUST_TEST_DATABASE_URL` and optional `DEVICETRUST_TEST_DATABASE_USER` for MigrationUpgradeTest during Maven verify. That test creates unique schemas, verifies both fresh and V028 upgrade paths, preserves a historical tenant, disables the inherited seed admin and validates checksums/repeat startup. It does not run destructive database clean/drop.
