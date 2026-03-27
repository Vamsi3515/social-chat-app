// filepath: c:\Users\VAMSI KRISHNA\Desktop\PROJECTS\INTERNSHIP\Mobile App Development\backend\auth-service\src\main\java\com\socialmedia\auth\config\SecurityConfig.java
package com.socialmedia.auth.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;

@Configuration
@EnableWebSecurity
public class SecurityConfig {

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
        http
                .csrf(csrf -> csrf.disable())
                .sessionManagement(manager -> manager.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(requests -> requests
                .requestMatchers(
                        "/register", "/login", "/api/auth/register", "/api/auth/login",
                        "/auth/send-otp", "/auth/verify-otp", "/auth/resend-otp",
                        "/send-otp", "/verify-otp", "/resend-otp",
                        "/otp/send", "/otp/verify", "/password-reset/**",
                        "/check-availability", "/auth/check-availability",
                        "/error", "/refresh", "/health", "/actuator/**",
                        "/swagger-ui/**", "/api-docs/**", "/swagger-ui.html",
                        "/account", "/logout",
                        "/users/*/fcm-token", "/users/*/username"  // Internal service-to-service calls
                ).permitAll()
                .anyRequest().authenticated()
                );
        return http.build();
    }

    @Bean
    public PasswordEncoder encoder() {
        return new BCryptPasswordEncoder(12);
    }
}
