package com.e24online.mdm.devicetrust;

import com.e24online.mdm.records.devices.DeviceTokenPrincipal;
import com.e24online.mdm.service.enrollment.DeviceCredentialService;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;
import static com.e24online.mdm.devicetrust.TrustStore.error;

@Service
public class ComplianceReportingService {
    private final TrustStore db;
    private final DeviceCredentialService credentials;
    private final CurrentComplianceEvaluator evaluator = new CurrentComplianceEvaluator();
    public ComplianceReportingService(TrustStore db,DeviceCredentialService credentials) { this.db=db; this.credentials=credentials; }
    public Policy policy(String tenant) {
        var rows=db.jdbc.queryForList("SELECT * FROM devicetrust_policy_config WHERE tenant_id=?",tenant);
        if(rows.isEmpty()) return new Policy(0,80,600,List.of());
        var p=rows.getFirst();
        var rules=db.json.readValue((String)p.get("checks_json"),CheckRule[].class);
        return new Policy(((Number)p.get("version")).longValue(),((Number)p.get("pass_score")).intValue(),((Number)p.get("max_age_seconds")).intValue(),List.of(rules));
    }
    public Policy publish(String tenant,PolicyRequest request,String actor) {
        Set<String> codes=new HashSet<>();
        for(CheckRule rule:request.checks()) if(!codes.add(rule.code())) throw error(HttpStatus.BAD_REQUEST,"DUPLICATE_POLICY_CHECK");
        return db.transaction(() -> {
            // Installation lock serializes first publish as well as concurrent edits and assessment commits.
            db.one("SELECT tenant_id FROM tenant_master WHERE tenant_id=? AND status='ACTIVE' AND NOT is_deleted FOR UPDATE",tenant);
            Policy old=policy(tenant);
            if(old.version()!=request.expectedVersion()) throw error(HttpStatus.CONFLICT,"POLICY_VERSION_CONFLICT");
            Policy next=new Policy(old.version()+1,request.passScore(),request.maxAgeSeconds(),List.copyOf(request.checks()));
            db.jdbc.update("""
                INSERT INTO devicetrust_policy_config(tenant_id,version,pass_score,max_age_seconds,checks_json) VALUES (?,?,?,?,?)
                ON CONFLICT(tenant_id) DO UPDATE SET version=EXCLUDED.version,pass_score=EXCLUDED.pass_score,
                  max_age_seconds=EXCLUDED.max_age_seconds,checks_json=EXCLUDED.checks_json,updated_at=now()
                """,tenant,next.version(),next.passScore(),next.maxAgeSeconds(),db.json.writeValueAsString(next.checks()));
            db.jdbc.update("INSERT INTO devicetrust_policy_history(tenant_id,version,policy_json) VALUES (?,?,?)",tenant,next.version(),db.json.writeValueAsString(next));
            db.audit(tenant,"POLICY_PUBLISHED",actor,Long.toString(next.version()));
            return next;
        });
    }
    public Evaluation preview(PolicyRequest request,Platform platform,List<Evidence> checks) {
        var result=evaluator.evaluate(new Policy(1,request.passScore(),request.maxAgeSeconds(),request.checks()),platform,
            new Assessment(UUID.randomUUID(),"preview",1,Instant.now(),checks),Instant.now());
        return new Evaluation(result.status(),result.score(),result.reasons(),result.findings().stream()
            .map(f -> new Finding(f.code(),f.outcome(),f.remediation(),"SIMULATION")).toList());
    }
    public DeviceTokenPrincipal device(String token,String device) {
        var principal=credentials.authenticateDeviceToken(token);
        if(!principal.enrollmentNo().equals(device)) throw error(HttpStatus.NOT_FOUND,"NOT_FOUND");
        db.one("""
            SELECT b.enrollment_no FROM devicetrust_device_binding b JOIN tenant_master t ON t.tenant_id=b.tenant_id
            WHERE b.tenant_id=? AND b.enrollment_no=? AND t.status='ACTIVE' AND NOT t.is_deleted
            """,principal.tenantId(),device);
        return principal;
    }
    public Map<String,Object> ingest(String token,String signature,Assessment assessment) {
        var principal=device(token,assessment.deviceId());
        return db.transaction(() -> {
            db.one("SELECT tenant_id FROM tenant_master WHERE tenant_id=? AND status='ACTIVE' AND NOT is_deleted FOR SHARE",principal.tenantId());
            var b=db.one("""
                SELECT b.*,e.status FROM devicetrust_device_binding b JOIN device_enrollment e ON e.id=b.enrollment_id
                WHERE b.tenant_id=? AND b.enrollment_no=? FOR UPDATE OF e
                """,principal.tenantId(),assessment.deviceId());
            if(!"ACTIVE".equals(b.get("status"))) throw error(HttpStatus.CONFLICT,"DEVICE_NOT_ACTIVE");
            if(signature==null || signature.length()>128 || !DeviceProof.verify((String)b.get("public_key_spki"),DeviceProof.assessment(principal.tenantId(),assessment),signature))
                throw error(HttpStatus.UNAUTHORIZED,"INVALID_ASSESSMENT_SIGNATURE");
            Policy policy=policy(principal.tenantId());
            if(assessment.policyVersion()!=policy.version() || policy.version()==0) throw error(HttpStatus.CONFLICT,"POLICY_REASSESSMENT_REQUIRED");
            if(assessment.collectedAt().isAfter(Instant.now().plusSeconds(30))) throw error(HttpStatus.BAD_REQUEST,"ASSESSMENT_IN_FUTURE");
            if(!db.jdbc.queryForList("SELECT 1 FROM devicetrust_assessment_history WHERE tenant_id=? AND assessment_id=?",principal.tenantId(),assessment.assessmentId()).isEmpty())
                throw error(HttpStatus.CONFLICT,"ASSESSMENT_REPLAY");
            var previous=db.jdbc.queryForList("SELECT collected_at FROM devicetrust_current_assessment WHERE tenant_id=? AND enrollment_no=?",principal.tenantId(),assessment.deviceId());
            if(!previous.isEmpty() && !assessment.collectedAt().isAfter(((Timestamp)previous.getFirst().get("collected_at")).toInstant()))
                throw error(HttpStatus.CONFLICT,"ASSESSMENT_OUT_OF_ORDER");
            Evaluation result;
            try { result=evaluator.evaluate(policy,Platform.valueOf((String)b.get("platform")),assessment,Instant.now()); }
            catch(IllegalArgumentException ex) { throw error(HttpStatus.BAD_REQUEST,"DUPLICATE_CHECK_CODE"); }
            db.jdbc.update("""
                INSERT INTO devicetrust_assessment_history(tenant_id,enrollment_no,assessment_id,subscriber_id,policy_version,score,
                  posture_status,reasons,findings_json,evidence_json,evidence_origin,platform,collected_at,valid_until)
                VALUES (?,?,?,?,?,?,?,?,?,?,'AGENT_SIGNED',?,?,?)
                """,principal.tenantId(),assessment.deviceId(),assessment.assessmentId(),b.get("subscriber_id"),policy.version(),result.score(),
                result.status().name(),result.reasons(),db.json.writeValueAsString(result.findings()),db.json.writeValueAsString(assessment),
                b.get("platform"),Timestamp.from(assessment.collectedAt()),Timestamp.from(assessment.collectedAt().plusSeconds(policy.maxAgeSeconds())));
            db.jdbc.update("""
                INSERT INTO devicetrust_current_assessment(tenant_id,enrollment_no,assessment_id,collected_at) VALUES (?,?,?,?)
                ON CONFLICT(tenant_id,enrollment_no) DO UPDATE SET assessment_id=EXCLUDED.assessment_id,collected_at=EXCLUDED.collected_at
                """,principal.tenantId(),assessment.deviceId(),assessment.assessmentId(),Timestamp.from(assessment.collectedAt()));
            db.audit(principal.tenantId(),"ASSESSMENT_ACCEPTED","device",assessment.assessmentId().toString());
            return current(principal.tenantId(),assessment.deviceId());
        });
    }
    public Map<String,Object> current(String tenant,String device) {
        var row=db.one("""
            SELECT b.enrollment_no AS device_id,b.subscriber_id,b.user_group,b.identity_category,b.platform,e.device_label,
              e.status AS enrollment_status,h.assessment_id,h.policy_version,h.score,h.posture_status,h.reasons,h.findings_json,
              h.collected_at,h.assessed_at,h.valid_until,p.version AS published_policy_version
            FROM devicetrust_device_binding b JOIN device_enrollment e ON e.id=b.enrollment_id
            LEFT JOIN devicetrust_current_assessment c ON c.tenant_id=b.tenant_id AND c.enrollment_no=b.enrollment_no
            LEFT JOIN devicetrust_assessment_history h ON h.tenant_id=c.tenant_id AND h.assessment_id=c.assessment_id
            LEFT JOIN devicetrust_policy_config p ON p.tenant_id=b.tenant_id
            WHERE b.tenant_id=? AND b.enrollment_no=?
            """,tenant,device);
        String reason=null;
        if(!"ACTIVE".equals(row.get("enrollment_status"))) reason="DEVICE_NOT_ACTIVE";
        else if(row.get("assessment_id")==null) reason="NO_ASSESSMENT";
        else if(!Objects.equals(row.get("policy_version"),row.get("published_policy_version"))) reason="POLICY_REASSESSMENT_REQUIRED";
        else if(!((Timestamp)row.get("valid_until")).toInstant().isAfter(Instant.now())) reason="EVIDENCE_EXPIRED";
        row.remove("published_policy_version");
        var findings=row.remove("findings_json");
        row.put("findings",findings==null?List.of():db.json.readValue((String)findings,Finding[].class));
        if(reason!=null) { row.put("posture_status","UNKNOWN"); row.put("score",null); row.put("reasons",reason); }
        // JDBC timestamps are converted explicitly for stable ISO-8601 API values.
        row.replaceAll((k,v) -> v instanceof Timestamp t?t.toInstant():v);
        return row;
    }
    public List<Map<String,Object>> devices(String tenant,String subscriber,int limit,String after) {
        var ids=db.jdbc.queryForList("""
            SELECT enrollment_no FROM devicetrust_device_binding WHERE tenant_id=? AND (CAST(? AS text) IS NULL OR subscriber_id=?)
              AND enrollment_no>? ORDER BY enrollment_no LIMIT ?
            """,tenant,subscriber,subscriber,after,Math.max(1,Math.min(limit,200)));
        return ids.stream().map(r -> current(tenant,(String)r.get("enrollment_no"))).toList();
    }
    public List<Map<String,Object>> history(String tenant,String device,int limit,long beforeId) {
        db.one("SELECT enrollment_no FROM devicetrust_device_binding WHERE tenant_id=? AND enrollment_no=?",tenant,device);
        return db.rows("""
            SELECT assessment_id,policy_version,score,posture_status,reasons,collected_at,assessed_at,valid_until,
              evidence_origin,platform FROM devicetrust_assessment_history WHERE tenant_id=? AND enrollment_no=?
              AND collected_at < ? ORDER BY collected_at DESC LIMIT ?
            """,tenant,device,Timestamp.from(Instant.ofEpochMilli(beforeId)),Math.max(1,Math.min(limit,200)));
    }
    public Map<String,Object> deEnroll(String tenant,String device,String actor) {
        return db.transaction(() -> {
            var binding=db.one("""
                SELECT b.enrollment_id FROM devicetrust_device_binding b JOIN device_enrollment e ON e.id=b.enrollment_id
                WHERE b.tenant_id=? AND b.enrollment_no=? FOR UPDATE OF e
                """,tenant,device);
            db.jdbc.update("""
                UPDATE device_enrollment SET status='DE_ENROLLED',de_enrolled_at=COALESCE(de_enrolled_at,now()),
                  modified_at=now(),modified_by=? WHERE id=?
                """,actor,binding.get("enrollment_id"));
            db.jdbc.update("""
                UPDATE device_agent_credential SET status='REVOKED',revoked_at=now(),revoked_by=?
                WHERE tenant_id=? AND device_enrollment_id=? AND status='ACTIVE'
                """,actor,tenant,binding.get("enrollment_id"));
            db.audit(tenant,"DEVICE_DE_ENROLLED",actor,device);
            return current(tenant,device);
        });
    }
}
