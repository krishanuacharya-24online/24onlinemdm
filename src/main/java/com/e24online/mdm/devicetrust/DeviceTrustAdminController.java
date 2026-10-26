package com.e24online.mdm.devicetrust;

import com.e24online.mdm.onboarding.TenantMachineAuth;
import com.e24online.mdm.service.BlockingDb;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import reactor.core.publisher.Mono;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;

@RestController
@RequestMapping("${api.version.prefix:v1}/admin/devicetrust")
@PreAuthorize("hasRole('PRODUCT_ADMIN')")
public class DeviceTrustAdminController {
    private final TrustStore db; private final TenantMachineAuth auth; private final ComplianceReportingService service; private final BlockingDb blocking;
    public DeviceTrustAdminController(TrustStore db,TenantMachineAuth auth,ComplianceReportingService service,BlockingDb blocking) {
        this.db=db; this.auth=auth; this.service=service; this.blocking=blocking;
    }
    private static String actorName(Authentication actor) {
        return actor.getPrincipal() instanceof com.e24online.mdm.records.user.UserPrincipal user ? user.username() : actor.getName();
    }
    @GetMapping("/installations")
    public Mono<List<Map<String,Object>>> installations(@RequestParam(defaultValue="100") int limit,@RequestParam(defaultValue="") String after) {
        return blocking.mono(() -> db.rows("""
            SELECT t.tenant_id,t.name,t.status,(SELECT MAX(c.last_used_at) FROM devicetrust_machine_credential c WHERE c.tenant_id=t.tenant_id) AS last_used_at
            FROM tenant_master t WHERE NOT t.is_deleted AND t.tenant_id>? ORDER BY t.tenant_id LIMIT ?
            """,after,Math.max(1,Math.min(200,limit))));
    }
    @PostMapping("/installations")
    public Mono<Map<String,Object>> create(@Valid @RequestBody Installation input,Authentication actor) {
        return blocking.mono(() -> db.transaction(() -> {
            db.jdbc.update("INSERT INTO tenant_master(tenant_id,name,created_by,modified_by) VALUES (?,?,?,?)",input.tenantId(),input.name(),actorName(actor),actorName(actor));
            db.audit(input.tenantId(),"INSTALLATION_REGISTERED",actorName(actor),input.tenantId());
            return Map.of("tenant_id",input.tenantId(),"name",input.name());
        }));
    }
    @PostMapping("/installations/{tenant}/credentials")
    public Mono<Map<String,Object>> rotate(@PathVariable String tenant,@Valid @RequestBody RotateCredential input,Authentication actor) {
        return blocking.mono(() -> auth.rotate(tenant,actorName(actor),input.ttlDays(),input.graceSeconds()));
    }
    @GetMapping("/installations/{tenant}/credentials")
    public Mono<List<Map<String,Object>>> metadata(@PathVariable String tenant) {
        return blocking.mono(() -> db.rows("""
            SELECT credential_id,scopes,created_at,expires_at,revoked_at,last_used_at FROM devicetrust_machine_credential
            WHERE tenant_id=? ORDER BY created_at DESC LIMIT 200
            """,tenant));
    }
    @PostMapping("/installations/{tenant}/credentials/{id}/revoke")
    public Mono<Map<String,Object>> revoke(@PathVariable String tenant,@PathVariable UUID id,Authentication actor) {
        return blocking.mono(() -> auth.revoke(tenant,id,actorName(actor)));
    }
    @GetMapping("/installations/{tenant}/policy")
    public Mono<Policy> policy(@PathVariable String tenant) { return blocking.mono(() -> service.policy(tenant)); }
    @PutMapping("/installations/{tenant}/policy")
    public Mono<Policy> publish(@PathVariable String tenant,@Valid @RequestBody PolicyRequest input,Authentication actor) {
        return blocking.mono(() -> service.publish(tenant,input,actorName(actor)));
    }
    @GetMapping("/installations/{tenant}/policy/history")
    public Mono<List<Map<String,Object>>> policies(@PathVariable String tenant,@RequestParam(defaultValue="9223372036854775807") long before) {
        return blocking.mono(() -> db.rows("SELECT version,policy_json,created_at FROM devicetrust_policy_history WHERE tenant_id=? AND version<? ORDER BY version DESC LIMIT 100",tenant,before));
    }
    public record Preview(@Valid @jakarta.validation.constraints.NotNull PolicyRequest policy,
        @jakarta.validation.constraints.NotNull Platform platform,
        @jakarta.validation.constraints.NotNull @jakarta.validation.constraints.Size(max=64) List<@Valid Evidence> checks) {}
    @PostMapping("/preview")
    public Mono<Evaluation> preview(@Valid @RequestBody Preview input) { return blocking.mono(() -> service.preview(input.policy(),input.platform(),input.checks())); }
    @GetMapping("/installations/{tenant}/devices")
    public Mono<List<Map<String,Object>>> devices(@PathVariable String tenant,@RequestParam(required=false) String subscriberId,
        @RequestParam(defaultValue="100") int limit,@RequestParam(defaultValue="") String after) {
        return blocking.mono(() -> service.devices(tenant,subscriberId,limit,after));
    }
    @GetMapping("/installations/{tenant}/devices/{id}/history")
    public Mono<List<Map<String,Object>>> history(@PathVariable String tenant,@PathVariable String id,
        @RequestParam(defaultValue="253402214400000") long before) { return blocking.mono(() -> service.history(tenant,id,100,before)); }
    @GetMapping("/installations/{tenant}/audit")
    public Mono<List<Map<String,Object>>> audit(@PathVariable String tenant,@RequestParam(defaultValue="9223372036854775807") long before) {
        return blocking.mono(() -> db.rows("SELECT id,event_type,actor,entity_id,created_at FROM devicetrust_audit WHERE tenant_id=? AND id<? ORDER BY id DESC LIMIT 100",tenant,before));
    }
}
