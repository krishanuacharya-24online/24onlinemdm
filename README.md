# 24online DeviceTrust

Device enrollment, current posture assessment and compliance reporting for the separate 24online platform. The companion Flutter application is **24online Verify**.

This repository is an integration pilot. Native signing/distribution, hardware attestation and real 24online AAA/VPN/certificate acceptance remain external release dependencies. Read the [actual validation and outstanding work](docs/devicetrust/IMPLEMENTATION_STATUS.md).

## Start here

- [Repository review](docs/devicetrust/CODE_REVIEW.md)
- [Architecture and security boundaries](docs/devicetrust/ARCHITECTURE.md)
- [API contract](docs/devicetrust/API_CONTRACT.md) and [generated OpenAPI](docs/openapi/devicetrust-openapi.json)
- [Installation, secure operator bootstrap and upgrades](docs/devicetrust/DEPLOYMENT.md)
- [Flutter agent](agents/verify/README.md), [screen inventory](agents/verify/docs/SCREEN_INVENTORY.md) and [platform support](agents/verify/docs/PLATFORM_SUPPORT.md)
- [Source requirements](NEW_UPDATE/24online_DeviceTrust_Codex_Master_Prompt.md)

The current local pilot uses **192.168.254.246:8080**. See [local Wi-Fi setup](docs/devicetrust/LOCAL_WIFI_PILOT.md).

## Build and run

Use JDK 25 and Maven 3.9+. Set JAVA_HOME explicitly if PATH still points at an older JDK.

```powershell
mvn clean verify
# Supply PostgreSQL credentials and a unique SECURITY_JWT_SECRET through your secret manager.
# For first install only, supply DEVICETRUST_BOOTSTRAP_USERNAME/PASSWORD (see deployment runbook).
java -jar target/24onlinemdm.jar
```

The historical JAR filename and com.e24online.mdm Java packages remain for deployment compatibility; Maven artifact ID is 24online-devicetrust. The new product operator console is `/ui/devicetrust`. Register an installation, issue a tenant machine credential, and publish its posture checks. Only an already-authenticated 24online portal may create subscriber enrollment context.

DeviceTrust does not authenticate network subscribers, grant or deny network access, operate RADIUS/CoA, manage VLAN/ACL/bandwidth, run billing, or issue/manage certificates. 24online owns those functions and its existing VPN certificate service. Integration SDK and reference portal adapter are in `src/main/java/com/e24online/mdm/integration/`; proprietary 24online source was not supplied or changed.

New policy scores start at 100 for every signed current snapshot. History never contributes penalties. Read-time expiry, changed policy and de-enrollment force UNKNOWN. Device results expose COMPLIANT/NON_COMPLIANT/UNKNOWN only. Legacy setup-key/QR routes return 410; old policy/agent routes default to retired. Historical migrations V001-V028 remain unchanged; V032-V034 apply to this checkout's lineage. The V029-V031 files mentioned by NEW_UPDATE belonged to a different missing archive.

## Validation

`mvn clean verify` builds the backend and browser assets. Set DEVICETRUST_TEST_DATABASE_URL to an isolated disposable PostgreSQL database to run migration upgrade tests. `tools/devicetrust/run-integration.ps1` runs real HTTP/PostgreSQL contracts and Chrome operator-console validation against a dedicated local fixture database. It creates fixture tenants; never run it against a customer database.

Flutter commands and actual platform build outcomes are documented in the agent README and implementation report. No signed native release or Docker image is implied by source generation or a passing unit test.

The prior product documentation is preserved in [docs/legacy/README.md](docs/legacy/README.md); older frozen requirements, OpenAPI snapshots, policy graph UI and Electron agent are historical compatibility references. NEW_UPDATE and the DeviceTrust documents supersede their product workflow.
