package com.e24online.mdm.devicetrust;

import com.e24online.mdm.integration.DeviceTrustClient;
import com.e24online.mdm.onboarding.AppLinkEnrollmentService;
import org.junit.jupiter.api.Test;
import java.net.URI;
import static org.junit.jupiter.api.Assertions.*;

class LocalPilotTest {
    @Test void onlyExplicitPrivateIpPilotAllowsHttp() {
        for(String ip:new String[]{"192.168.254.246","10.0.0.4","172.16.1.2","172.31.255.1"}) assertTrue(AppLinkEnrollmentService.privateIPv4(ip));
        for(String ip:new String[]{"8.8.8.8","172.32.1.2","192.168.999.1","example.org","10.0.0.1.evil.test","127.0.0.1","010.0.0.1"}) assertFalse(AppLinkEnrollmentService.privateIPv4(ip));
        assertThrows(IllegalArgumentException.class,() -> new DeviceTrustClient(URI.create("http://192.168.254.246:8080/v1"),"tenant","secret"));
        assertDoesNotThrow(() -> new DeviceTrustClient(URI.create("http://192.168.254.246:8080/v1"),"tenant","secret",true));
        assertThrows(IllegalArgumentException.class,() -> new DeviceTrustClient(URI.create("http://8.8.8.8/v1"),"tenant","secret",true));
    }
}
