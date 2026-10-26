package com.e24online.mdm.devicetrust;

import com.e24online.mdm.onboarding.TenantMachineAuth;
import com.e24online.mdm.service.BlockingDb;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;
import reactor.core.publisher.Mono;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;

@RestController
@RequestMapping("${api.version.prefix:v1}/integrations/24online/device-trust")
public class DeviceTrustIntegrationController {
    private final TenantMachineAuth auth; private final ComplianceReportingService service; private final BlockingDb blocking;
    public DeviceTrustIntegrationController(TenantMachineAuth auth,ComplianceReportingService service,BlockingDb blocking) {
        this.auth=auth; this.service=service; this.blocking=blocking;
    }
    @GetMapping("/policy")
    public Mono<Policy> policy(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret) {
        return blocking.mono(() -> service.policy(auth.require(tenant,secret,"policy")));
    }
    @PutMapping("/policy")
    public Mono<Policy> policy(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,@Valid @RequestBody PolicyRequest input) {
        return blocking.mono(() -> service.publish(auth.require(tenant,secret,"policy"),input,"24online"));
    }
    @GetMapping("/devices")
    public Mono<List<Map<String,Object>>> devices(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,
        @RequestParam(required=false) String subscriberId,@RequestParam(defaultValue="100") int limit,@RequestParam(defaultValue="") String after) {
        return blocking.mono(() -> service.devices(auth.require(tenant,secret,"reporting"),subscriberId,limit,after));
    }
    @GetMapping("/devices/{id}")
    public Mono<Map<String,Object>> current(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,@PathVariable String id) {
        return blocking.mono(() -> service.current(auth.require(tenant,secret,"reporting"),id));
    }
    @GetMapping("/devices/{id}/history")
    public Mono<List<Map<String,Object>>> history(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,
        @PathVariable String id,@RequestParam(defaultValue="100") int limit,@RequestParam(defaultValue="253402214400000") long before) {
        return blocking.mono(() -> service.history(auth.require(tenant,secret,"reporting"),id,limit,before));
    }
    @PostMapping("/devices/{id}/de-enroll")
    public Mono<Map<String,Object>> deEnroll(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,@PathVariable String id) {
        return blocking.mono(() -> service.deEnroll(auth.require(tenant,secret,"lifecycle"),id,"24online"));
    }
}
