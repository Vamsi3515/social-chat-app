package com.socialmedia.gateway.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.cloud.gateway.route.RouteLocator;
import org.springframework.cloud.gateway.route.builder.RouteLocatorBuilder;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class GatewayConfig {

    @Value("${AUTH_SERVICE_URL:http://localhost:8081}")
    private String authServiceUrl;
    
    @Value("${SOCIAL_SERVICE_URL:http://localhost:8082}")
    private String socialServiceUrl;

    @Bean
    public RouteLocator customRouteLocator(RouteLocatorBuilder builder) {
        return builder.routes()
            .route("auth-service", r -> r
                .path("/api/auth/**")
                .filters(f -> f
                    .stripPrefix(2)
                    .addRequestHeader("X-Gateway-Source", "api-gateway")
                    .retry(config -> config.setRetries(3)))
                .uri(authServiceUrl))
            
            .route("social-service", r -> r
                .path("/api/social/**")
                .filters(f -> f
                    .stripPrefix(2)
                    .addRequestHeader("X-Gateway-Source", "api-gateway")
                    .retry(config -> config.setRetries(3)))
                .uri(socialServiceUrl))
            
            .route("websocket-service", r -> r
                .path("/ws/**")
                .uri(socialServiceUrl))
            
            .route("calls", r -> r
                .path("/api/calls/**")
                .filters(f -> f
                    .stripPrefix(1)
                    .addRequestHeader("X-Gateway-Source", "api-gateway")
                    .retry(config -> config.setRetries(3)))
                .uri(socialServiceUrl))
            
            .build();
    }
}
