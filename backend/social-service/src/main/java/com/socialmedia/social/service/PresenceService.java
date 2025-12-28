package com.socialmedia.social.service;

import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;

import java.util.concurrent.ConcurrentHashMap;

@Service
public class PresenceService {

    private final ConcurrentHashMap<Long, String> presenceMap = new ConcurrentHashMap<>();
    private final SimpMessagingTemplate messagingTemplate;

    public PresenceService(SimpMessagingTemplate messagingTemplate) {
        this.messagingTemplate = messagingTemplate;
    }

    public void markOnline(Long userId, String sessionId) {
        if (userId == null) return;
        presenceMap.put(userId, sessionId);
        // Broadcast USER_CONNECTED
        try {
            java.util.Map<String, Object> payload = new java.util.HashMap<>();
            payload.put("type", "USER_CONNECTED");
            payload.put("userId", userId);
            messagingTemplate.convertAndSend("/topic/presence", payload);
            System.out.println("[PRESENCE] ONLINE userId=" + userId);
        } catch (Exception e) {
            System.out.println("[PRESENCE] Failed to broadcast USER_CONNECTED: " + e.getMessage());
        }
    }

    public void markOffline(Long userId, String sessionId) {
        if (userId == null) return;
        // Only remove if sessionId matches current mapping to avoid racing sessions
        String existing = presenceMap.get(userId);
        if (existing != null && (sessionId == null || existing.equals(sessionId))) {
            presenceMap.remove(userId);
            try {
                java.util.Map<String, Object> payload = new java.util.HashMap<>();
                payload.put("type", "USER_DISCONNECTED");
                payload.put("userId", userId);
                messagingTemplate.convertAndSend("/topic/presence", payload);
                System.out.println("[PRESENCE] OFFLINE userId=" + userId);
            } catch (Exception e) {
                System.out.println("[PRESENCE] Failed to broadcast USER_DISCONNECTED: " + e.getMessage());
            }
        }
    }

    public boolean isOnline(Long userId) {
        return presenceMap.containsKey(userId);
    }
}
