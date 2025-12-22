package com.socialmedia.gateway.config;

import org.springframework.cloud.gateway.route.RouteLocator;
import org.springframework.cloud.gateway.route.builder.RouteLocatorBuilder;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class GatewayConfig {

    @Bean
    public RouteLocator customRouteLocator(RouteLocatorBuilder builder) {
        return builder.routes()
            .route("auth-service", r -> r
                .path("/api/auth/**")
                .filters(f -> f
                    .stripPrefix(2)
                    .addRequestHeader("X-Gateway-Source", "api-gateway")
                    .retry(config -> config.setRetries(3)))
                .uri("http://localhost:8081"))
            
            .route("social-service", r -> r
                .path("/api/social/**")
                .filters(f -> f
                    .stripPrefix(2)
                    .addRequestHeader("X-Gateway-Source", "api-gateway")
                    .retry(config -> config.setRetries(3)))
                .uri("http://localhost:8082"))
            .route("calls", r -> r
                .path("/api/calls/**")
                .filters(f -> f
                    .stripPrefix(2)
                    .addRequestHeader("X-Gateway-Source", "api-gateway")
                    .retry(config -> config.setRetries(3)))
                .uri("http://localhost:8082"))
            
            .build();
    }
}
