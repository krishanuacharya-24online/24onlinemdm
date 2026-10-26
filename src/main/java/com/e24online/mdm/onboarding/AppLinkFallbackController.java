package com.e24online.mdm.onboarding;

import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.server.ServerWebExchange;

@Controller
public class AppLinkFallbackController {
    @GetMapping("/onboard/{id}")
    public String fallback(ServerWebExchange exchange) {
        exchange.getResponse().getHeaders().setCacheControl("no-store");
        exchange.getResponse().getHeaders().set("Referrer-Policy","no-referrer");
        return "devicetrust_install";
    }
    @GetMapping("/ui/devicetrust")
    public String operator() { return "devicetrust_console"; }
}
