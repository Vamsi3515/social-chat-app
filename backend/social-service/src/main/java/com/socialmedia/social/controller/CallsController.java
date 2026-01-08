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
    public ResponseEntity<CallLog> logCall(@RequestAttribute("userId") Long userId, @RequestBody Map<String, Object> payload) {
        if (userId == null) return ResponseEntity.status(401).build();
        
        CallLog call = new CallLog();
        call.setInitiatorId(userId);
        
        // Map toUserId from payload
        if (payload.get("toUserId") != null) {
            call.setReceiverId(((Number) payload.get("toUserId")).longValue());
        }
        
        // Map isVideo to callType
        if (payload.get("isVideo") != null) {
            boolean isVideo = (Boolean) payload.get("isVideo");
            call.setCallType(isVideo ? "VIDEO" : "AUDIO");
        } else {
            call.setCallType("AUDIO"); // Default to AUDIO
        }
        
        // Set default status
        call.setStatus("INITIATED");
        
        CallLog saved = callLogRepository.save(call);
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
        
        // Only allow initiator or receiver to update the call
        if (!call.getInitiatorId().equals(userId) && !call.getReceiverId().equals(userId)) {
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
        
        // Only allow initiator or receiver to delete their own call history
        if (call.getInitiatorId().equals(userId)) {
            call.setDeletedForInitiator(true);
        } else if (call.getReceiverId().equals(userId)) {
            call.setDeletedForReceiver(true);
        } else {
            return ResponseEntity.status(403).build();
        }
        
        CallLog updated = callLogRepository.save(call);
        return ResponseEntity.ok(Map.of("message", "Call deleted successfully", "callId", callId));
    }
}