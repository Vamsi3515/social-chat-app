package com.socialmedia.social.controller;

import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.messaging.simp.SimpMessageHeaderAccessor;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Controller;
import lombok.RequiredArgsConstructor;
import com.socialmedia.social.service.FCMService;
import java.util.Map;

/**
 * Handles WebSocket call signaling events
 * 
 * Responsibilities:
 * 1. Receive call signaling events (CALL_INVITE, CALL_ACCEPT, CALL_REJECT, CALL_END)
 * 2. Extract user IDs from session and payload
 * 3. Forward events to the recipient
 * 4. Log all events for debugging
 * 
 * Events flow:
 * - CALL_INVITE: Caller -> Backend -> Receiver
 * - CALL_ACCEPT: Receiver -> Backend -> Caller
 * - CALL_REJECT: Receiver -> Backend -> Caller
 * - CALL_END: Either -> Backend -> Other
 */
@Controller
@RequiredArgsConstructor
public class CallSignalingController {

    private final SimpMessagingTemplate messagingTemplate;
    private final FCMService fcmService;
    private final com.socialmedia.social.service.BlockService blockService;

    @MessageMapping("/call.signal")
    public void handleCallSignal(
            @Payload Map<String, Object> message,
            SimpMessageHeaderAccessor headerAccessor) {
        try {
            // Extract sending user ID from WebSocket session
            Long senderUserId = extractUserIdFromSession(headerAccessor);
            if (senderUserId == null) {
                logError("handleCallSignal", "Sender userId not found in session");
                return;
            }

            // Extract event type (frontend sends "signalType")
            String eventType = (String) message.get("signalType");
            if (eventType == null) {
                logError("handleCallSignal", "Missing signalType in message");
                return;
            }

            // Extract recipient user ID
            Long recipientUserId = extractRecipientUserId(message);
            if (recipientUserId == null) {
                logError("handleCallSignal", "Recipient userId not found in message");
                return;
            }
            
            // ✅ BLOCKING FIX: Check if either user has blocked the other
            if (blockService.isEitherBlocked(senderUserId, recipientUserId)) {
                logError("handleCallSignal", "Call blocked: users have blocking relationship");
                // Send rejection back to caller
                Map<String, Object> rejectionPayload = new java.util.HashMap<>();
                rejectionPayload.put("type", "CALL_REJECT");
                rejectionPayload.put("fromUserId", recipientUserId);
                rejectionPayload.put("toUserId", senderUserId);
                rejectionPayload.put("reason", "blocked");
                rejectionPayload.put("actorUsername", "Unknown"); // Blocked user, don't reveal identity
                Map<String, Object> rejection = new java.util.HashMap<>();
                rejection.put("type", "CALL_REJECT");
                rejection.put("payload", rejectionPayload);
                messagingTemplate.convertAndSend("/topic/calls." + senderUserId, rejection);
                return;
            }

            // Log the event
            logInfo("handleCallSignal", 
                String.format("Event: %s | From: %d | To: %d", eventType, senderUserId, recipientUserId),
                message.get("payload"));

            // Validate state transitions based on event type
            if (!isValidEventTransition(eventType)) {
                logError("handleCallSignal", "Invalid event type: " + eventType);
                return;
            }

            // Prepare response with sender info included
            Map<String, Object> payload = (Map<String, Object>) message.getOrDefault("payload", new java.util.HashMap<>());
            if (payload instanceof java.util.HashMap) {
                payload = new java.util.HashMap<>(payload);
            }
            payload.put("fromUserId", senderUserId);
            payload.put("type", eventType);

            // Forward to recipient
            Map<String, Object> response = new java.util.HashMap<>();
            response.put("type", eventType);
            response.put("payload", payload);

            // Use topic-based pub/sub for more reliable delivery (not user queues)
            String destination = "/topic/calls." + recipientUserId;
            logInfo("handleCallSignal", 
                String.format("Forwarding to %s", destination),
                response);

            messagingTemplate.convertAndSend(
                destination,
                response
            );

            // ✅ ENABLE FCM FOR CALLS (Data-Only High Priority)
            // This is required to wake the app from "Killed" state.
            // FCMService now sends this as a priority=high, content=data-only message.
            if ("CALL_INVITE".equals(eventType)) {
                try {
                    String channelName = (String) payload.getOrDefault("channelName", "default-call");
                    boolean isVideo = Boolean.parseBoolean(String.valueOf(payload.getOrDefault("isVideo", false)));
                    fcmService.onIncomingCall(recipientUserId, senderUserId, channelName, isVideo);
                    logInfo("handleCallSignal", "Triggered FCM for CALL_INVITE to user " + recipientUserId + " (video=" + isVideo + ")", null);
                } catch (Exception e) {
                    logError("handleCallSignal", "FCM error for incoming call: " + e.getMessage());
                }
            }

            logInfo("handleCallSignal", 
                String.format("✓ Forwarded %s from user %d to user %d", eventType, senderUserId, recipientUserId),
                null);

        } catch (Exception e) {
            logError("handleCallSignal", "Exception: " + e.getMessage());
            e.printStackTrace();
        }
    }

    /**
     * Extract user ID from WebSocket session attributes
     */
    private Long extractUserIdFromSession(SimpMessageHeaderAccessor accessor) {
        try {
            if (accessor == null || accessor.getSessionAttributes() == null) {
                return null;
            }
            
            Object userIdObj = accessor.getSessionAttributes().get("userId");
            if (userIdObj instanceof Long) {
                return (Long) userIdObj;
            }
            
            if (userIdObj != null) {
                return Long.parseLong(userIdObj.toString());
            }
            
            return null;
        } catch (Exception e) {
            logError("extractUserIdFromSession", e.getMessage());
            return null;
        }
    }

    /**
     * Extract recipient user ID from message payload
     */
    private Long extractRecipientUserId(Map<String, Object> message) {
        try {
            // Try direct toUserId field
            Object toUserIdObj = message.get("toUserId");
            if (toUserIdObj != null) {
                if (toUserIdObj instanceof Long) {
                    return (Long) toUserIdObj;
                }
                return Long.parseLong(toUserIdObj.toString());
            }

            // Try from payload
            Object payloadObj = message.get("payload");
            if (payloadObj instanceof Map) {
                Map<String, Object> payload = (Map<String, Object>) payloadObj;
                Object toUserIdPayload = payload.get("toUserId");
                if (toUserIdPayload != null) {
                    if (toUserIdPayload instanceof Long) {
                        return (Long) toUserIdPayload;
                    }
                    return Long.parseLong(toUserIdPayload.toString());
                }
            }

            return null;
        } catch (Exception e) {
            logError("extractRecipientUserId", e.getMessage());
            return null;
        }
    }

    /**
     * Validate if event type is a known call signaling event
     */
    private boolean isValidEventTransition(String eventType) {
        return eventType != null && (
            eventType.equals("CALL_INVITE") ||
            eventType.equals("CALL_ACCEPT") ||
            eventType.equals("CALL_REJECT") ||
            eventType.equals("CALL_END")
        );
    }

    /**
     * Log info message
     */
    private void logInfo(String method, String message, Object payload) {
        System.out.println("[CallSignalingController] " + method + " | " + message);
        if (payload != null) {
            System.out.println("[CallSignalingController] Payload: " + payload);
        }
    }

    /**
     * Log error message
     */
    private void logError(String method, String message) {
        System.out.println("[CallSignalingController] ✗ " + method + " | ERROR: " + message);
    }
}
