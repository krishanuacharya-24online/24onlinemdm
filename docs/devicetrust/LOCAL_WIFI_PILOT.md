# Local Wi-Fi pilot

Per the user's current preference, use this computer's active Wi-Fi IPv4 address rather than a domain:

| Setting | Value |
|---|---|
| Wi-Fi IPv4 observed on 26 October 2026 | 192.168.254.246 |
| Backend origin | http://192.168.254.246:8080 |
| Agent API root | http://192.168.254.246:8080/v1 |
| Operator console | http://192.168.254.246:8080/ui/devicetrust |
| Verified-link host setting for debug pilot | 192.168.254.246 |
| Portal return URL | Unconfigured; the real 24online portal was not supplied |

The address belongs to the Wi-Fi adapter with gateway 192.168.254.1. Other VMware/WSL/Ethernet addresses were deliberately not selected. DHCP can change this IP; update the local settings when it changes. Both client and server must be reachable on the same trusted test network. No firewall/network policy was changed by DeviceTrust.

## Start the local backend

Supply the PostgreSQL URL/user/password and a random JWT secret through your local environment. For first installation, also supply the explicit operator bootstrap variables described in DEPLOYMENT.md. Do not reuse production machine secrets on a plaintext LAN.

```powershell
pwsh -File ops/devicetrust/start-local-wifi.ps1
```

The script binds the application to 192.168.254.246:8080, sets DEVICETRUST_PUBLIC_ORIGIN, explicitly enables DEVICETRUST_LOCAL_PILOT_ENABLED and opts out of Secure cookies for this local HTTP test. It does not start or overwrite an existing database, install a firewall rule or fabricate a portal. If DHCP changes the address, pass `-WifiIp <new-private-IP>`.

## Build/debug the agent

```powershell
cd agents/verify
flutter build apk --debug --dart-define-from-file=config/local-wifi.json
# On a Windows runner with Visual Studio C++ tools and symlink support:
flutter run -d windows --dart-define-from-file=config/local-wifi.json
```

`config/local-wifi.json` contains public network settings only. Release mode rejects VERIFY_LOCAL_HTTP. Normal releases still require owned HTTPS origins and signed verified-domain association. Android debug's manifest permits cleartext and the local `onlineverify` wrapper; the release manifest retains cleartext prohibition and HTTPS App Links.

An authenticated local 24online integration creates an onboarding session. In this explicit pilot mode the response includes `launch_uri` with `onlineverify://launch?url=<encoded IP-based link>`. Present it as an explicit Open Verify button in the authenticated test portal. The app still validates the configured exact IP, API port, UUID, ticket constraints and identity approval proof. There is no manual username/setup-key bypass. The IP test handoff is not a verified production Android App Link or Apple Universal Link.

The Java SDK's four-argument constructor accepts a final `true` only for explicit private-IPv4 HTTP pilot transport; its normal constructor remains HTTPS-only. The real 24online developer must integrate PortalOnboardingAdapter after its authenticated subscriber flow.

## Validation

The private-IP policy has Java and Dart negative tests for public IPs, mismatched ports and accidental HTTP without opt-in. `tools/devicetrust/run-integration.ps1 -WifiPilot` exercises generated IP-based launch links through the real Flutter client and Java/PostgreSQL server using a disposable loopback test database. This does not prove physical phone reachability or domain association, which require target-device tests.
