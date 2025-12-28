package com.socialmedia.social.controller;

import lombok.RequiredArgsConstructor;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Controller;

/**
 * Simple controller to test broadcasting from server to clients.
 * Client sends to `/app/test.broadcast` and server forwards to `/topic/test`.
 */
@Controller
@RequiredArgsConstructor
public class TestWebSocketController {

    private final SimpMessagingTemplate messagingTemplate;

    @MessageMapping("/test.broadcast")
    public void broadcastTest(@Payload Object payload) {
        try {
            // Forward payload to /topic/test
            messagingTemplate.convertAndSend("/topic/test", payload);
        } catch (Exception e) {
            System.out.println("[TestWebSocketController] Error broadcasting: " + e.getMessage());
        }
    }
}
