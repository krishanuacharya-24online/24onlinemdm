package com.e24online.mdm.integration;

import com.e24online.mdm.devicetrust.TrustContracts.*;
import tools.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.*;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;

/** Server-side SDK for the separate 24online portal. Never embed this credential in Verify. */
public final class DeviceTrustClient {
    private final URI base;
    private final String tenant,secret;
    private final ObjectMapper json=new ObjectMapper();
    private final HttpClient http=HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NEVER).connectTimeout(Duration.ofSeconds(10)).build();
    public DeviceTrustClient(URI base,String tenant,String secret) {
        this(base,tenant,secret,false);
    }
    /** Explicit private-LAN development transport; never use for production credentials. */
    public DeviceTrustClient(URI base,String tenant,String secret,boolean localPilot) {
        boolean pilot=localPilot && "http".equals(base.getScheme()) && com.e24online.mdm.onboarding.AppLinkEnrollmentService.privateIPv4(base.getHost());
        if((!"https".equals(base.getScheme()) && !pilot) || base.getHost()==null || base.getUserInfo()!=null || base.getQuery()!=null || base.getFragment()!=null || !"/v1".equals(base.getPath()))
            throw new IllegalArgumentException("Owned HTTPS API origin ending in /v1 required");
        this.base=base; this.tenant=Objects.requireNonNull(tenant); this.secret=Objects.requireNonNull(secret);
    }
    public Map<String,Object> createEnrollment(StartSession verifiedPortalSession) throws IOException,InterruptedException {
        return object(send("/integrations/24online/onboarding-sessions","POST",verifiedPortalSession));
    }
    public Map<String,Object> enrollment(UUID id) throws IOException,InterruptedException {
        return object(send("/integrations/24online/onboarding-sessions/"+id,"GET",null));
    }
    public Map<String,Object> approve(UUID id,Approval exactFingerprintConfirmedBySubscriber) throws IOException,InterruptedException {
        return object(send("/integrations/24online/onboarding-sessions/"+id+"/approve","POST",exactFingerprintConfirmedBySubscriber));
    }
    public Map<String,Object> cancel(UUID id) throws IOException,InterruptedException {
        return object(send("/integrations/24online/onboarding-sessions/"+id+"/cancel","POST",Map.of()));
    }
    public Map<String,Object> current(UUID enrollment) throws IOException,InterruptedException {
        return object(send("/integrations/24online/device-trust/devices/"+enrollment,"GET",null));
    }
    public List<?> devices(String subscriber,int limit,String after) throws IOException,InterruptedException {
        String query="?subscriberId="+URLEncoder.encode(subscriber,StandardCharsets.UTF_8)+"&limit="+Math.max(1,Math.min(limit,200))+"&after="+URLEncoder.encode(after,StandardCharsets.UTF_8);
        return json.readValue(send("/integrations/24online/device-trust/devices"+query,"GET",null),List.class);
    }
    public Policy policy() throws IOException,InterruptedException { return json.readValue(send("/integrations/24online/device-trust/policy","GET",null),Policy.class); }
    public Policy publish(PolicyRequest policy) throws IOException,InterruptedException { return json.readValue(send("/integrations/24online/device-trust/policy","PUT",policy),Policy.class); }
    public Map<String,Object> deEnroll(UUID enrollment) throws IOException,InterruptedException {
        return object(send("/integrations/24online/device-trust/devices/"+enrollment+"/de-enroll","POST",Map.of()));
    }
    @SuppressWarnings("unchecked") private Map<String,Object> object(String body) { return json.readValue(body,Map.class); }
    private String send(String path,String method,Object body) throws IOException,InterruptedException {
        URI target=URI.create(base.toString()+path);
        if(!Objects.equals(base.getHost(),target.getHost()) || base.getPort()!=target.getPort() || !base.getScheme().equals(target.getScheme()))
            throw new IllegalArgumentException("Cross-origin request rejected");
        var request=HttpRequest.newBuilder(target).timeout(Duration.ofSeconds(20)).header("X-Tenant-Id",tenant).header("X-Tenant-Secret",secret)
            .header("Content-Type","application/json").method(method,body==null?HttpRequest.BodyPublishers.noBody():HttpRequest.BodyPublishers.ofString(json.writeValueAsString(body))).build();
        var response=http.send(request,HttpResponse.BodyHandlers.ofInputStream());
        try(var stream=response.body()) {
            if(response.statusCode()<200 || response.statusCode()>=300) throw new IOException("DeviceTrust request failed: HTTP "+response.statusCode());
            byte[] bytes=stream.readNBytes(1024*1024+1);
            if(bytes.length>1024*1024) throw new IOException("DeviceTrust response exceeded size limit");
            return new String(bytes,StandardCharsets.UTF_8);
        }
    }
    @Override public String toString() { return "DeviceTrustClient(credentials redacted)"; }
}
