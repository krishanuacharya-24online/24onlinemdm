package com.e24online.mdm.devicetrust;

import com.e24online.mdm.config.ApiVersionConfig;
import io.micrometer.core.instrument.MeterRegistry;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.server.*;
import reactor.core.publisher.Mono;
import java.util.concurrent.TimeUnit;

/** Low-cardinality latency/count/error metrics; never label metrics with identities or secrets. */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
public class DeviceTrustMetricsFilter implements WebFilter {
    private final MeterRegistry meters;
    private final String prefix;
    public DeviceTrustMetricsFilter(MeterRegistry meters,ApiVersionConfig api) { this.meters=meters; this.prefix=api.getPrefix(); }
    @Override public Mono<Void> filter(ServerWebExchange exchange,WebFilterChain chain) {
        String path=exchange.getRequest().getPath().value();
        String component=path.startsWith(prefix+"/integrations/24online/")?"tenant":
            path.startsWith(prefix+"/agent/device-trust/") || path.startsWith(prefix+"/agent/app-link/")?"agent":
            path.startsWith(prefix+"/admin/devicetrust")?"operator":null;
        if(component==null) return chain.filter(exchange);
        long start=System.nanoTime();
        return chain.filter(exchange).doFinally(_ -> {
            var status=exchange.getResponse().getStatusCode();
            meters.timer("devicetrust.http","component",component,"status",status==null?"200":Integer.toString(status.value()))
                .record(System.nanoTime()-start,TimeUnit.NANOSECONDS);
        });
    }
}
