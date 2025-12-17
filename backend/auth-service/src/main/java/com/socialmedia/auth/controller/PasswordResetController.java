package com.socialmedia.auth.controller;

import com.socialmedia.auth.dto.PasswordResetConfirm;
import com.socialmedia.auth.dto.PasswordResetRequest;
import com.socialmedia.auth.service.AuthService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.responses.ApiResponses;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/password-reset")
@Tag(name = "Password Reset", description = "Password reset and recovery endpoints")
public class PasswordResetController {
    
    private final AuthService authService;

    public PasswordResetController(AuthService authService) {
        this.authService = authService;
    }
    
    @PostMapping("/request")
    @Operation(summary = "Request password reset", description = "Send password reset email to user")
    @ApiResponses(value = {
        @ApiResponse(responseCode = "200", description = "Password reset email sent successfully"),
        @ApiResponse(responseCode = "404", description = "User not found with the provided email")
    })
    public ResponseEntity<Map<String, String>> requestPasswordReset(
            @Valid @RequestBody PasswordResetRequest request) {
        
        authService.initiatePasswordReset(request.getEmail());
        
        return ResponseEntity.ok(Map.of(
            "message", "If the email exists in our system, a password reset link has been sent"
        ));
    }
    
    @PostMapping("/confirm")
    @Operation(summary = "Reset password", description = "Reset password using the token from email")
    @ApiResponses(value = {
        @ApiResponse(responseCode = "200", description = "Password reset successfully"),
        @ApiResponse(responseCode = "400", description = "Invalid or expired token"),
        @ApiResponse(responseCode = "400", description = "Token already used")
    })
    public ResponseEntity<Map<String, String>> confirmPasswordReset(
            @Valid @RequestBody PasswordResetConfirm request) {
        
        authService.resetPassword(request.getToken(), request.getNewPassword());
        
        return ResponseEntity.ok(Map.of(
            "message", "Password has been reset successfully"
        ));
    }
}
