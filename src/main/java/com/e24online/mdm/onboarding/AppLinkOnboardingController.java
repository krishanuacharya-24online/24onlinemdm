package com.e24online.mdm.onboarding;

import com.e24online.mdm.devicetrust.TrustContracts.*;
import com.e24online.mdm.service.BlockingDb;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;
import reactor.core.publisher.Mono;
import java.util.*;

@RestController
@RequestMapping("${api.version.prefix:v1}/integrations/24online/onboarding-sessions")
public class AppLinkOnboardingController {
    private final TenantMachineAuth auth; private final AppLinkEnrollmentService enrollment; private final BlockingDb blocking;
    public AppLinkOnboardingController(TenantMachineAuth auth,AppLinkEnrollmentService enrollment,BlockingDb blocking) {
        this.auth=auth; this.enrollment=enrollment; this.blocking=blocking;
    }
    @PostMapping
    public Mono<Map<String,Object>> start(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,
        @Valid @RequestBody StartSession request) {
        return blocking.mono(() -> enrollment.start(auth.require(tenant,secret,"onboarding"),request));
    }
    @GetMapping("/{id}")
    public Mono<Map<String,Object>> status(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,@PathVariable UUID id) {
        return blocking.mono(() -> enrollment.status(auth.require(tenant,secret,"onboarding"),id));
    }
    @PostMapping("/{id}/approve")
    public Mono<Map<String,Object>> approve(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,
        @PathVariable UUID id,@Valid @RequestBody Approval request) {
        return blocking.mono(() -> enrollment.approve(auth.require(tenant,secret,"onboarding"),id,request));
    }
    @PostMapping("/{id}/cancel")
    public Mono<Map<String,Object>> cancel(@RequestHeader("X-Tenant-Id") String tenant,@RequestHeader("X-Tenant-Secret") String secret,@PathVariable UUID id) {
        return blocking.mono(() -> enrollment.cancel(auth.require(tenant,secret,"onboarding"),id));
    }
}
