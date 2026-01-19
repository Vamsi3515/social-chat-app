package com.socialmedia.auth.controller;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.socialmedia.auth.entity.User;
import com.socialmedia.auth.repository.UserRepository;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;

import java.util.Map;

/**
 * User controller for inter-service communication
 * Provides endpoints for other services to fetch user data
 */
@Slf4j
@RestController
@RequestMapping("/users")
@RequiredArgsConstructor
@Tag(name = "Users", description = "Internal user service endpoints")
public class UserController {

    private final UserRepository userRepository;

    @Operation(summary = "Get user FCM token", description = "Get the FCM token for a user (internal service call)")
    @GetMapping("/{userId}/fcm-token")
    public ResponseEntity<String> getFCMToken(@PathVariable Long userId) {
        try {
            User user = userRepository.findById(userId)
                    .orElseThrow(() -> new RuntimeException("User not found"));

            if (user.getFcmToken() == null || user.getFcmToken().isEmpty()) {
                return ResponseEntity.noContent().build();
            }

            return ResponseEntity.ok(user.getFcmToken());
        } catch (Exception e) {
            log.error("Error fetching FCM token for user {}: {}", userId, e.getMessage());
            return ResponseEntity.notFound().build();
        }
    }

    @Operation(summary = "Save user FCM token", description = "Save or update FCM token for a user")
    @PostMapping("/{userId}/fcm-token")
    public ResponseEntity<?> saveFCMToken(@PathVariable Long userId, @RequestBody Map<String, String> request) {
        try {
            log.info("[DEBUG] UserController.saveFCMToken() called for userId: {}", userId);
            log.info("[DEBUG] Request body keys: {}", request.keySet());
            
            String fcmToken = request.get("fcmToken");
            log.info("[DEBUG] FCM Token from request: {}", fcmToken != null ? fcmToken.substring(0, Math.min(20, fcmToken.length())) + "..." : "NULL");
            
            if (fcmToken == null) {
                log.warn("[DEBUG] fcmToken is NULL in request body");
            }
            
            User user = userRepository.findById(userId)
                    .orElseThrow(() -> new RuntimeException("User not found"));
            
            log.info("[DEBUG] User found: {} ({})", user.getUsername(), user.getId());
            log.info("[DEBUG] Current token in DB: {}", user.getFcmToken() != null ? user.getFcmToken().substring(0, Math.min(20, user.getFcmToken().length())) + "..." : "NULL");

            if (fcmToken != null && !fcmToken.isEmpty()) {
                if (!fcmToken.equals(user.getFcmToken())) {
                    log.info("[DEBUG] Token is different, updating...");
                    user.setFcmToken(fcmToken);
                    userRepository.save(user);
                    log.info("[FCM] ✅ Saved FCM token for user {}: {}...", userId, fcmToken.substring(0, Math.min(20, fcmToken.length())));
                } else {
                    log.info("[DEBUG] Token is same as current, skipping update");
                }
            } else {
                log.warn("[DEBUG] fcmToken is empty or null, not updating");
            }

            return ResponseEntity.ok(Map.of("message", "FCM token saved successfully"));
        } catch (Exception e) {
            log.error("[DEBUG] Error saving FCM token for user {}: {}", userId, e.getMessage());
            log.error("[DEBUG] Exception type: {}", e.getClass().getName());
            log.error("[DEBUG] Stack trace: ", e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of("error", e.getMessage()));
        }
    }

    @Operation(summary = "Get user username", description = "Get username for a user (internal service call)")
    @GetMapping("/{userId}/username")
    public ResponseEntity<String> getUsername(@PathVariable Long userId) {
        try {
            User user = userRepository.findById(userId)
                    .orElseThrow(() -> new RuntimeException("User not found"));

            return ResponseEntity.ok(user.getUsername());
        } catch (Exception e) {
            log.error("Error fetching username for user {}: {}", userId, e.getMessage());
            return ResponseEntity.notFound().build();
        }
    }
}
