package com.socialmedia.social.controller;

import com.socialmedia.social.entity.CallLog;
import com.socialmedia.social.repository.CallLogRepository;
import com.socialmedia.social.service.AgoraTokenService;
import io.swagger.v3.oas.annotations.Operation;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/calls")
public class CallsController {

    private AgoraTokenService tokenService;
    private CallLogRepository callLogRepository;

    public CallsController(AgoraTokenService tokenService, CallLogRepository callLogRepository) {
        this.tokenService = tokenService;
        this.callLogRepository = callLogRepository;
    }

    @GetMapping("/token")
    @Operation(summary = "Get Agora token for a channel. Requires authentication.")
    public ResponseEntity<Map<String, String>> getToken(@RequestAttribute("userId") Long userId,
                                                        @RequestParam String channel,
                                                        @RequestParam int uid) {
        if (userId == null) return ResponseEntity.status(401).build();

        String token = tokenService.buildRtcToken(channel, uid);
        String appId = tokenService.getAppId();
        return ResponseEntity.ok(Map.of("appId", appId, "token", token));
    }

    @PostMapping
    @Operation(summary = "Log call start. Requires authentication.")
    public ResponseEntity<CallLog> logCall(@RequestAttribute("userId") Long userId, @RequestBody CallLog payload) {
        if (userId == null) return ResponseEntity.status(401).build();
        // Ensure the callerId matches authenticated user for security
        if (payload.getCallerId() == null) {
            payload.setCallerId(userId);
        } else if (!payload.getCallerId().equals(userId)) {
            return ResponseEntity.status(403).build();
        }
        payload.setInitiatorId(userId);
        // Set default status if not provided
        if (payload.getStatus() == null || payload.getStatus().isEmpty()) {
            payload.setStatus("initiated");
        }
        CallLog saved = callLogRepository.save(payload);
        return ResponseEntity.ok(saved);
    }

    @PutMapping("/{callId}/status")
    @Operation(summary = "Update call status (rejected, accepted, ended, missed). Requires authentication.")
    public ResponseEntity<CallLog> updateCallStatus(
            @PathVariable Long callId,
            @RequestAttribute("userId") Long userId,
            @RequestBody Map<String, Object> updateRequest) {
        if (userId == null) return ResponseEntity.status(401).build();
        
        var callOptional = callLogRepository.findById(callId);
        if (callOptional.isEmpty()) {
            return ResponseEntity.notFound().build();
        }
        
        CallLog call = callOptional.get();
        
        // Only allow callers to update their own calls
        if (!call.getCallerId().equals(userId) && !call.getCalleeId().equals(userId)) {
            return ResponseEntity.status(403).build();
        }
        
        // Update status
        String newStatus = (String) updateRequest.get("status");
        if (newStatus != null && !newStatus.isEmpty()) {
            call.setStatus(newStatus);
        }
        
        // Update duration if provided
        Object durationObj = updateRequest.get("duration");
        if (durationObj != null) {
            if (durationObj instanceof Number) {
                call.setDuration(((Number) durationObj).longValue());
            }
        }
        
        CallLog updated = callLogRepository.save(call);
        return ResponseEntity.ok(updated);    }

    @GetMapping("/history")
    @Operation(summary = "Get call history for the authenticated user. Returns both incoming and outgoing calls, most recent first.")
    public ResponseEntity<?> getCallHistory(@RequestAttribute("userId") Long userId) {
        if (userId == null) return ResponseEntity.status(401).build();
        return ResponseEntity.ok(callLogRepository.findCallLogsForUser(userId));
    }

    @DeleteMapping("/{callId}")
    @Operation(summary = "Delete a call from history for the authenticated user (soft delete). Requires authentication.")
    public ResponseEntity<?> deleteCall(
            @PathVariable Long callId,
            @RequestAttribute("userId") Long userId) {
        if (userId == null) return ResponseEntity.status(401).build();
        
        var callOptional = callLogRepository.findById(callId);
        if (callOptional.isEmpty()) {
            return ResponseEntity.notFound().build();
        }
        
        CallLog call = callOptional.get();
        
        // Only allow caller or callee to delete their own call history
        if (call.getCallerId().equals(userId)) {
            call.setDeletedForCaller(true);
        } else if (call.getCalleeId().equals(userId)) {
            call.setDeletedForCallee(true);
        } else {
            return ResponseEntity.status(403).build();
        }
        
        CallLog updated = callLogRepository.save(call);
        return ResponseEntity.ok(Map.of("message", "Call deleted successfully", "callId", callId));
    }
}