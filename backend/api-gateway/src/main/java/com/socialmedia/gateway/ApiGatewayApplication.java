package com.socialmedia.gateway;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.reactive.CorsWebFilter;
import org.springframework.web.cors.reactive.UrlBasedCorsConfigurationSource;

@SpringBootApplication
public class ApiGatewayApplication {
    public static void main(String[] args) {
        SpringApplication.run(ApiGatewayApplication.class, args);
    }

    @Bean
    public CorsWebFilter corsWebFilter() {
        CorsConfiguration corsConfig = new CorsConfiguration();
        corsConfig.addAllowedOriginPattern("http://localhost:*");
        corsConfig.addAllowedOriginPattern("http://127.0.0.1:*");
        corsConfig.addAllowedOriginPattern("http://192.168.*:*");
        corsConfig.addAllowedOriginPattern("http://10.*:*");
        corsConfig.addAllowedOriginPattern("http://172.16.*:*");
        corsConfig.addAllowedOriginPattern("http://172.17.*:*");
        corsConfig.addAllowedOriginPattern("http://172.18.*:*");
        corsConfig.addAllowedOriginPattern("http://172.19.*:*");
        corsConfig.addAllowedOriginPattern("http://172.2*:*");
        corsConfig.addAllowedOriginPattern("http://172.30.*:*");
        corsConfig.addAllowedOriginPattern("http://172.31.*:*");
        corsConfig.addAllowedHeader("*");
        corsConfig.addAllowedMethod("*");
        corsConfig.setAllowCredentials(true);
        corsConfig.addExposedHeader("Authorization");

        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", corsConfig);

        return new CorsWebFilter(source);
    }
}
