package com.e24online.mdm.onboarding;

import com.e24online.mdm.devicetrust.*;
import com.e24online.mdm.service.enrollment.DeviceCredentialService;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import java.net.URI;
import java.security.MessageDigest;
import java.nio.charset.StandardCharsets;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;
import static com.e24online.mdm.devicetrust.TrustStore.error;

@Service
public class AppLinkEnrollmentService {
    private final TrustStore db;
    private final DeviceCredentialService credentials;
    private final String publicOrigin;
    private final boolean localPilotEnabled;
    public AppLinkEnrollmentService(TrustStore db, DeviceCredentialService credentials,
        @Value("${devicetrust.public-origin:}") String publicOrigin,
        @Value("${devicetrust.local-pilot-enabled:false}") boolean localPilotEnabled) {
        this.db=db; this.credentials=credentials; this.publicOrigin=publicOrigin; this.localPilotEnabled=localPilotEnabled;
    }
    public Map<String,Object> start(String tenant, StartSession input) {
        URI origin;
        try { origin=URI.create(publicOrigin); } catch (IllegalArgumentException ex) { throw error(HttpStatus.SERVICE_UNAVAILABLE,"PUBLIC_HTTPS_ORIGIN_REQUIRED"); }
        boolean https="https".equals(origin.getScheme()) && (origin.getPort()==-1 || origin.getPort()==443);
        boolean pilot=localPilotEnabled && "http".equals(origin.getScheme()) && privateIPv4(origin.getHost());
        if ((!https && !pilot) || origin.getHost()==null || origin.getUserInfo()!=null ||
            origin.getQuery()!=null || origin.getFragment()!=null || !(origin.getPath().isEmpty() || origin.getPath().equals("/")))
            throw error(HttpStatus.SERVICE_UNAVAILABLE,"PUBLIC_HTTPS_ORIGIN_REQUIRED");
        UUID id=UUID.randomUUID(); String ticket=DeviceProof.secret(); Instant expires=Instant.now().plusSeconds(300);
        return db.transaction(() -> {
            db.jdbc.update("""
                INSERT INTO devicetrust_onboarding_session(session_id,tenant_id,subscriber_id,portal_session_ref,user_group,
                  identity_category,ticket_hash,state,expires_at) VALUES (?,?,?,?,?,?,?,'PENDING',?)
                """,id,tenant,input.subscriberId(),input.portalSessionRef(),input.userGroup(),input.identityCategory(),DeviceProof.hash(ticket),Timestamp.from(expires));
            db.audit(tenant,"SESSION_CREATED","24online",id.toString());
            String link=publicOrigin.replaceAll("/$","")+"/onboard/"+id+"?ticket="+ticket+"&tenant="+tenant;
            var result=new LinkedHashMap<String,Object>();
            result.put("session_id",id); result.put("launch_url",link); result.put("state","PENDING"); result.put("expires_at",expires);
            if(localPilotEnabled) result.put("launch_uri","onlineverify://launch?url="+java.net.URLEncoder.encode(link,StandardCharsets.UTF_8));
            return result;
        });
    }
    public Map<String,Object> status(String tenant, UUID id) {
        var s=db.one("SELECT * FROM devicetrust_onboarding_session WHERE session_id=? AND tenant_id=?",id,tenant);
        var result=new LinkedHashMap<String,Object>();
        result.put("session_id",id); result.put("state",expired(s)?"EXPIRED":s.get("state")); result.put("expires_at",time(s,"expires_at"));
        if(s.get("key_fingerprint")!=null) result.put("key_fingerprint",s.get("key_fingerprint"));
        if(s.get("device_label")!=null) result.put("device_label",s.get("device_label"));
        return result;
    }
    public Map<String,Object> approve(String tenant, UUID id, Approval approval) {
        return db.transaction(() -> {
            var s=lock(id); requireTenant(s,tenant); requireState(s,"CLAIMED");
            if (!approval.portalSessionRef().equals(s.get("portal_session_ref")) || !approval.keyFingerprint().equals(s.get("key_fingerprint")))
                throw error(HttpStatus.CONFLICT,"APPROVAL_BINDING_MISMATCH");
            db.jdbc.update("UPDATE devicetrust_onboarding_session SET state='APPROVED' WHERE session_id=?",id);
            db.audit(tenant,"KEY_APPROVED","24online",id.toString());
            return Map.of("state","APPROVED");
        });
    }
    public Map<String,Object> cancel(String tenant, UUID id) {
        return db.transaction(() -> {
            var s=lock(id); requireTenant(s,tenant);
            if ("ACTIVE".equals(s.get("state"))) throw error(HttpStatus.CONFLICT,"SESSION_ALREADY_ACTIVE");
            db.jdbc.update("UPDATE devicetrust_onboarding_session SET state='CANCELLED' WHERE session_id=?",id);
            db.audit(tenant,"SESSION_CANCELLED","24online",id.toString());
            return Map.of("state","CANCELLED");
        });
    }
    public Map<String,Object> claim(UUID id, Claim input) {
        chargeAttempt(id);
        String fingerprint;
        try { fingerprint=DeviceProof.hash(DeviceProof.publicKey(input.publicKeySpki()).getEncoded()); }
        catch (IllegalArgumentException ex) { throw error(HttpStatus.BAD_REQUEST,"INVALID_ED25519_KEY"); }
        return db.transaction(() -> {
            var s=lock(id); requireTicket(s,input.launchTicket()); requireState(s,"PENDING");
            String challenge=DeviceProof.secret();
            db.jdbc.update("""
                UPDATE devicetrust_onboarding_session SET state='CLAIMED',public_key_spki=?,key_fingerprint=?,
                  activation_challenge=?,agent_id=?,platform=?,device_label=?,device_fingerprint=? WHERE session_id=?
                """,input.publicKeySpki(),fingerprint,challenge,input.agentId(),input.platform().name(),input.deviceLabel(),input.deviceFingerprint(),id);
            db.audit((String)s.get("tenant_id"),"SESSION_CLAIMED","agent",id.toString());
            return Map.of("state","CLAIMED","activation_challenge",challenge,"key_fingerprint",fingerprint);
        });
    }
    public Map<String,Object> activate(UUID id, Activation input) {
        chargeAttempt(id);
        return db.transaction(() -> {
            var s=lock(id); requireTicket(s,input.launchTicket()); requireState(s,"APPROVED");
            String tenant=(String)s.get("tenant_id");
            // A disabled installation cannot activate outstanding sessions.
            db.one("SELECT tenant_id FROM tenant_master WHERE tenant_id=? AND status='ACTIVE' AND NOT is_deleted FOR SHARE",tenant);
            if (!DeviceProof.verify((String)s.get("public_key_spki"),DeviceProof.activation(tenant,id,(String)s.get("activation_challenge")),input.challengeSignature()))
                throw error(HttpStatus.UNAUTHORIZED,"INVALID_DEVICE_PROOF");
            String enrollment=UUID.randomUUID().toString();
            Long enrollmentId=db.jdbc.queryForObject("""
                INSERT INTO device_enrollment(tenant_id,enrollment_no,enrollment_method,status,agent_id,device_label,device_fingerprint,created_by,modified_by)
                VALUES (?,?,'APP_LINK','ACTIVE',?,?,?,'24online-portal','24online-portal') RETURNING id
                """,Long.class,tenant,enrollment,s.get("agent_id"),s.get("device_label"),s.get("device_fingerprint"));
            db.jdbc.update("""
                INSERT INTO devicetrust_device_binding(tenant_id,enrollment_no,enrollment_id,session_id,subscriber_id,portal_session_ref,
                  user_group,identity_category,platform,public_key_spki,key_fingerprint) VALUES (?,?,?,?,?,?,?,?,?,?,?)
                """,tenant,enrollment,enrollmentId,id,s.get("subscriber_id"),s.get("portal_session_ref"),s.get("user_group"),s.get("identity_category"),
                s.get("platform"),s.get("public_key_spki"),s.get("key_fingerprint"));
            var issued=credentials.createCredential(tenant,enrollmentId,"app-link");
            db.jdbc.update("UPDATE devicetrust_onboarding_session SET state='ACTIVE',enrollment_no=?,activation_challenge=NULL WHERE session_id=?",enrollment,id);
            db.audit(tenant,"DEVICE_ACTIVATED","agent",enrollment);
            return Map.of("enrollmentNo",enrollment,"deviceToken",issued.rawToken(),"deviceTokenExpiresAt",issued.savedCredential().getExpiresAt());
        });
    }
    private void chargeAttempt(UUID id) {
        // Autocommit before the enrollment transaction: rejected proofs cannot roll back the retry budget.
        int updated=db.jdbc.update("UPDATE devicetrust_onboarding_session SET attempt_count=attempt_count+1 WHERE session_id=? AND attempt_count<10",id);
        if(updated!=1) throw error(HttpStatus.TOO_MANY_REQUESTS,"SESSION_RETRY_LIMIT");
    }
    public static boolean privateIPv4(String host) {
        if(host==null || !host.matches("[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+")) return false;
        try {
            if(Arrays.stream(host.split("\\.")).anyMatch(part -> part.length()>1 && part.startsWith("0"))) return false;
            int[] parts=Arrays.stream(host.split("\\.")).mapToInt(Integer::parseInt).toArray();
            if(Arrays.stream(parts).anyMatch(v -> v<0 || v>255)) return false;
            return parts[0]==10 || (parts[0]==192 && parts[1]==168) || (parts[0]==172 && parts[1]>=16 && parts[1]<=31);
        } catch(NumberFormatException ex) { return false; }
    }
    private Map<String,Object> lock(UUID id) { return db.one("SELECT * FROM devicetrust_onboarding_session WHERE session_id=? FOR UPDATE",id); }
    private static boolean expired(Map<String,Object> s) { return !time(s,"expires_at").isAfter(Instant.now()); }
    private static Instant time(Map<String,Object> s,String name) { return ((Timestamp)s.get(name)).toInstant(); }
    private static void requireTenant(Map<String,Object> s,String tenant) {
        if(!tenant.equals(s.get("tenant_id"))) throw error(HttpStatus.NOT_FOUND,"NOT_FOUND");
    }
    private static void requireState(Map<String,Object> s,String expected) {
        if (expired(s)) throw error(HttpStatus.GONE,"SESSION_EXPIRED");
        if(!expected.equals(s.get("state"))) throw error(HttpStatus.CONFLICT,"SESSION_STATE_CONFLICT");
    }
    private static void requireTicket(Map<String,Object> s,String ticket) {
        if(!MessageDigest.isEqual(DeviceProof.hash(ticket).getBytes(StandardCharsets.US_ASCII),((String)s.get("ticket_hash")).getBytes(StandardCharsets.US_ASCII)))
            throw error(HttpStatus.UNAUTHORIZED,"INVALID_LAUNCH_TICKET");
    }
}
