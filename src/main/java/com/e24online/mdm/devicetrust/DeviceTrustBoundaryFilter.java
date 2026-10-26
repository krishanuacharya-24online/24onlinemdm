package com.e24online.mdm.devicetrust;

import com.e24online.mdm.config.ApiVersionConfig;
import com.github.benmanes.caffeine.cache.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.annotation.Order;
import org.springframework.core.Ordered;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.server.*;
import reactor.core.publisher.Mono;
import java.time.Duration;
import java.util.concurrent.atomic.AtomicInteger;

/** Gate retired routes before authentication; bounded per-peer/per-tenant request budgets. */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE+1)
public class DeviceTrustBoundaryFilter implements WebFilter {
    private final boolean legacy;
    private final String prefix;
    private final Cache<String,Budget> budgets=Caffeine.newBuilder().maximumSize(20000).expireAfterWrite(Duration.ofMinutes(1)).build();
    private record Budget(long minute,AtomicInteger count) {}
    public DeviceTrustBoundaryFilter(ApiVersionConfig config,@Value("${devicetrust.legacy-enabled:false}") boolean legacy) {
        this.prefix=config.getPrefix(); this.legacy=legacy;
    }
    @Override public Mono<Void> filter(ServerWebExchange exchange,WebFilterChain chain) {
        String path=exchange.getRequest().getPath().value();
        boolean retiredEnrollment=path.startsWith(prefix+"/agent/enrollment/") || path.equals(prefix+"/devices/enrollments/setup-keys");
        boolean modern=path.startsWith(prefix+"/agent/app-link/") || path.startsWith(prefix+"/agent/device-trust/") ||
            path.startsWith(prefix+"/integrations/24online/") || path.startsWith(prefix+"/admin/devicetrust");
        if(retiredEnrollment || (!legacy && path.startsWith(prefix+"/") && !modern)) {
            exchange.getResponse().setStatusCode(HttpStatus.GONE);
            return exchange.getResponse().setComplete();
        }
        if(!legacy && (path.equals("/ui") || path.equals("/ui/") || (path.startsWith("/ui/") && !path.equals("/ui/devicetrust")))) {
            exchange.getResponse().setStatusCode(HttpStatus.TEMPORARY_REDIRECT);
            exchange.getResponse().getHeaders().setLocation(java.net.URI.create("/ui/devicetrust"));
            return exchange.getResponse().setComplete();
        }
        if(modern) {
            exchange.getResponse().getHeaders().setCacheControl("no-store");
            String peer=exchange.getRequest().getRemoteAddress()==null?"unknown":exchange.getRequest().getRemoteAddress().getAddress().getHostAddress();
            String tenant=exchange.getRequest().getHeaders().getFirst("X-Tenant-Id");
            if(!allow("peer:"+peer,180) || (tenant!=null && !allow("tenant:"+tenant,600))) {
                exchange.getResponse().setStatusCode(HttpStatus.TOO_MANY_REQUESTS);
                exchange.getResponse().getHeaders().set("Retry-After","60");
                return exchange.getResponse().setComplete();
            }
        }
        return chain.filter(exchange);
    }
    private boolean allow(String key,int limit) {
        if(key.length()>128) return false;
        long minute=System.currentTimeMillis()/60000;
        Budget budget=budgets.asMap().compute(key,(_,old) -> old==null || old.minute()!=minute?new Budget(minute,new AtomicInteger()):old);
        return budget.count().incrementAndGet()<=limit;
    }
}
