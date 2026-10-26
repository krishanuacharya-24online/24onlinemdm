# Integration notes

See the canonical [backend contract](../../../docs/devicetrust/API_CONTRACT.md), [architecture](../../../docs/devicetrust/ARCHITECTURE.md), [security limitations](../SECURITY.md) and [platform support matrix](PLATFORM_SUPPORT.md).

Verify supports only institution-configured HTTPS service and link origins. Build settings are VERIFY_API_BASE (ending in /v1), VERIFY_LINK_HOST and optional non-secret HTTPS VERIFY_PORTAL_RETURN_URL. VERIFY_LOCAL_HTTP is restricted to localhost/private IPv4 debug tests; the user-requested Wi-Fi pilot uses 192.168.254.246. Release mode rejects the flag. The stored device credential is tied to the original full API root; no silent server changes are allowed.

The NEW_UPDATE Flutter prompt refers to source not present in this checkout. New source was implemented here against the actual Java contract, with two explicit corrections: the desktop scheme must start with a letter (`onlineverify`), and assessment requests include policyVersion plus the approved key's X-Device-Signature. The backend's agent policy read endpoint supplies current applicability/version. Outcome codes remain PASS/FAIL/UNKNOWN/NOT_SUPPORTED. No authoritative client score is calculated.

The separate 24online portal supplies authenticated subscriber/group/guest identity only on its server. PortalOnboardingAdapter is a Java reference boundary; the host portal must connect it to its real authenticated session and CSRF-protected actions. It is not a replacement login service. The server-side SDK credentials must never reach the Flutter app or browser. App activation requires approval of the exact claim key fingerprint in the same portal session.

If no app is installed, users get signed distribution through institutional channels or real approved stores, then return to the portal for a new session. No app store URL or release signing identity was invented. Association generation requires real release identifiers and must be deployed/tested on the institution-owned host.
