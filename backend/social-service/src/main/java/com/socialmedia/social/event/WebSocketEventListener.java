package com.socialmedia.social.event;

import com.socialmedia.social.service.PresenceService;
import org.springframework.context.event.EventListener;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.messaging.SessionConnectedEvent;
import org.springframework.web.socket.messaging.SessionDisconnectEvent;

/**
 * WebSocket event listener to handle connect/disconnect and presence broadcasting.
 * Stores presence in-memory (ConcurrentHashMap inside PresenceService) and broadcasts
 * USER_CONNECTED / USER_DISCONNECTED events to /topic/presence.
 */
@Component
public class WebSocketEventListener {

    private final PresenceService presenceService;

    public WebSocketEventListener(PresenceService presenceService) {
        this.presenceService = presenceService;
    }

    @EventListener
    public void handleWebSocketConnectListener(SessionConnectedEvent event) {
        try {
            StompHeaderAccessor headerAccessor = StompHeaderAccessor.wrap(event.getMessage());
            Object sessionId = headerAccessor.getSessionId();
            System.out.println("[WS] CONNECTED session=" + sessionId);

            Object userIdObj = headerAccessor.getSessionAttributes() != null ? headerAccessor.getSessionAttributes().get("userId") : null;
            if (userIdObj != null) {
                Long userId = Long.parseLong(userIdObj.toString());
                presenceService.markOnline(userId, sessionId != null ? sessionId.toString() : null);
            }
        } catch (Exception e) {
            System.out.println("[WS] CONNECTED - error obtaining session/user: " + e.getMessage());
        }
    }

    @EventListener
    public void handleWebSocketDisconnectListener(SessionDisconnectEvent event) {
        try {
            StompHeaderAccessor headerAccessor = StompHeaderAccessor.wrap(event.getMessage());
            Object sessionId = headerAccessor.getSessionId();
            System.out.println("[WS] DISCONNECTED session=" + sessionId);

            Object userIdObj = headerAccessor.getSessionAttributes() != null ? headerAccessor.getSessionAttributes().get("userId") : null;
            if (userIdObj != null) {
                Long userId = Long.parseLong(userIdObj.toString());
                presenceService.markOffline(userId, sessionId != null ? sessionId.toString() : null);
            }
        } catch (Exception e) {
            System.out.println("[WS] DISCONNECTED - error obtaining session/user: " + e.getMessage());
        }
    }
}
