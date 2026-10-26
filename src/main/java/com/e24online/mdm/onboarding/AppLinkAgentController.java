package com.e24online.mdm.onboarding;

import com.e24online.mdm.devicetrust.TrustContracts.*;
import com.e24online.mdm.service.BlockingDb;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;
import reactor.core.publisher.Mono;
import java.util.*;

@RestController
@RequestMapping("${api.version.prefix:v1}/agent/app-link/sessions")
public class AppLinkAgentController {
    private final AppLinkEnrollmentService enrollment; private final BlockingDb blocking;
    public AppLinkAgentController(AppLinkEnrollmentService enrollment,BlockingDb blocking) { this.enrollment=enrollment; this.blocking=blocking; }
    @PostMapping("/{id}/claim")
    public Mono<Map<String,Object>> claim(@PathVariable UUID id,@Valid @RequestBody Claim input) {
        return blocking.mono(() -> enrollment.claim(id,input));
    }
    @PostMapping("/{id}/activate")
    public Mono<Map<String,Object>> activate(@PathVariable UUID id,@Valid @RequestBody Activation input) {
        return blocking.mono(() -> enrollment.activate(id,input));
    }
}
