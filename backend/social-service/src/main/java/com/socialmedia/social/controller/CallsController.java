package com.socialmedia.social.controller;

import com.socialmedia.social.entity.CallLog;
import com.socialmedia.social.repository.CallLogRepository;
import com.socialmedia.social.service.AgoraTokenService;
import io.swagger.v3.oas.annotations.Operation;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("")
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
    @Operation(summary = "Log call start/stop. Requires authentication.")
    public ResponseEntity<CallLog> logCall(@RequestAttribute("userId") Long userId, @RequestBody CallLog payload) {
        if (userId == null) return ResponseEntity.status(401).build();
        // Ensure the callerId matches authenticated user for security
        if (payload.getCallerId() == null) {
            payload.setCallerId(userId);
        } else if (!payload.getCallerId().equals(userId)) {
            return ResponseEntity.status(403).build();
        }
        payload.setInitiatorId(userId);
        // If status is 'ended' and duration field is missing, set default 0
        if ("ended".equalsIgnoreCase(payload.getStatus()) && payload.getDuration() == null) {
            payload.setDuration(0L);
        }
        CallLog saved = callLogRepository.save(payload);
        return ResponseEntity.ok(saved);
    }

    @GetMapping("/calls/history")
    @Operation(summary = "Get call history for the authenticated user. Returns both incoming and outgoing calls, most recent first.")
    public ResponseEntity<?> getCallHistory(@RequestAttribute("userId") Long userId) {
        if (userId == null) return ResponseEntity.status(401).build();
        return ResponseEntity.ok(callLogRepository.findCallLogsForUser(userId));
    }
}
