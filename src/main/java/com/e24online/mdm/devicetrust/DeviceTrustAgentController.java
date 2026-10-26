package com.e24online.mdm.devicetrust;

import com.e24online.mdm.service.BlockingDb;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;
import reactor.core.publisher.Mono;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;

@RestController
@RequestMapping("${api.version.prefix:v1}/agent/device-trust")
public class DeviceTrustAgentController {
    private final ComplianceReportingService service; private final BlockingDb blocking;
    public DeviceTrustAgentController(ComplianceReportingService service,BlockingDb blocking) { this.service=service; this.blocking=blocking; }
    @PostMapping("/assessments")
    public Mono<Map<String,Object>> assess(@RequestHeader("X-Device-Token") String token,@RequestHeader("X-Device-Signature") String signature,
        @Valid @RequestBody Assessment input) { return blocking.mono(() -> service.ingest(token,signature,input)); }
    @GetMapping("/devices/{id}/current")
    public Mono<Map<String,Object>> current(@RequestHeader("X-Device-Token") String token,@PathVariable String id) {
        return blocking.mono(() -> service.current(service.device(token,id).tenantId(),id));
    }
    @GetMapping("/devices/{id}/policy")
    public Mono<Policy> policy(@RequestHeader("X-Device-Token") String token,@PathVariable String id) {
        return blocking.mono(() -> service.policy(service.device(token,id).tenantId()));
    }
}
