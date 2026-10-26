package com.e24online.mdm.integration;

import com.e24online.mdm.devicetrust.TrustContracts.*;
import java.io.IOException;
import java.util.*;

/** Reference adapter, invoked ONLY after the existing portal authenticates its subscriber. */
public final class PortalOnboardingAdapter {
    public record VerifiedPortalIdentity(String subscriberId,String portalSessionRef,String group,String category) {}
    private final DeviceTrustClient client;
    public PortalOnboardingAdapter(DeviceTrustClient client) { this.client=client; }
    public Map<String,Object> checkDevice(VerifiedPortalIdentity identity) throws IOException,InterruptedException {
        return client.createEnrollment(new StartSession(identity.subscriberId(),identity.portalSessionRef(),identity.group(),identity.category()));
    }
    public Map<String,Object> confirm(VerifiedPortalIdentity identity,UUID session,String explicitlyConfirmedFingerprint) throws IOException,InterruptedException {
        // The host portal must retain session ownership server-side and protect its approval POST with CSRF.
        return client.approve(session,new Approval(identity.portalSessionRef(),explicitlyConfirmedFingerprint));
    }
}
