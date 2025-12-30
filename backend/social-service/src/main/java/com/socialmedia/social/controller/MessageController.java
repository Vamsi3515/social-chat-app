package com.socialmedia.social.controller;

import com.socialmedia.social.dto.ConversationResponse;
import com.socialmedia.social.dto.MessageRequest;
import com.socialmedia.social.dto.MessageResponse;
import com.socialmedia.social.service.MessageService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.http.ResponseEntity;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.messaging.simp.SimpMessageHeaderAccessor;
import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@Controller
@RequiredArgsConstructor
public class MessageController {

    private final MessageService messageService;
    private final org.springframework.messaging.simp.SimpMessagingTemplate messagingTemplate;

    @PostMapping("/messages")
    @ResponseBody
    public ResponseEntity<MessageResponse> sendMessage(
            @Valid @RequestBody MessageRequest request,
            @RequestAttribute("userId") Long userId) {
        MessageResponse response = messageService.sendMessage(request, userId);
        return ResponseEntity.ok(response);
    }

    @GetMapping("/messages/conversation/{otherUserId}")
    @ResponseBody
    public ResponseEntity<Page<MessageResponse>> getConversation(
            @PathVariable Long otherUserId,
            @RequestAttribute("userId") Long userId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "50") int size) {
        Pageable pageable = PageRequest.of(page, size);
        Page<MessageResponse> messages = messageService.getConversation(userId, otherUserId, pageable);
        return ResponseEntity.ok(messages);
    }

    @PutMapping("/messages/{messageId}/read")
    @ResponseBody
    public ResponseEntity<Void> markAsRead(
            @PathVariable Long messageId,
            @RequestAttribute("userId") Long userId) {
        messageService.markAsRead(messageId, userId);
        return ResponseEntity.ok().build();
    }

    @PutMapping("/messages/conversation/{otherUserId}/read")
    @ResponseBody
    public ResponseEntity<Void> markConversationAsRead(
            @PathVariable Long otherUserId,
            @RequestAttribute("userId") Long userId) {
        messageService.markConversationAsRead(userId, otherUserId);
        return ResponseEntity.ok().build();
    }

    @GetMapping("/messages/unread-count")
    @ResponseBody
    public ResponseEntity<Long> getUnreadCount(
            @RequestAttribute("userId") Long userId) {
        Long count = messageService.getUnreadCount(userId);
        return ResponseEntity.ok(count);
    }

    @GetMapping("/messages/unread")
    @ResponseBody
    public ResponseEntity<List<MessageResponse>> getUnreadMessages(
            @RequestAttribute("userId") Long userId) {
        List<MessageResponse> messages = messageService.getUnreadMessages(userId);
        return ResponseEntity.ok(messages);
    }

    @GetMapping("/messages/conversations")
    @ResponseBody
    public ResponseEntity<List<ConversationResponse>> getConversations(
            @RequestAttribute("userId") Long userId) {
        List<ConversationResponse> conversations = messageService.getConversations(userId);
        return ResponseEntity.ok(conversations);
    }

    @DeleteMapping("/messages/conversation/{otherUserId}")
    @ResponseBody
    public ResponseEntity<Void> deleteConversation(
            @PathVariable Long otherUserId,
            @RequestAttribute("userId") Long userId) {
        messageService.deleteConversation(userId, otherUserId);
        return ResponseEntity.noContent().build();
    }

    @MessageMapping("/chat.send")
    public void sendMessageViaWebSocket(
            @Payload MessageRequest request,
            SimpMessageHeaderAccessor headerAccessor) {
        try {
            Object userIdObj = headerAccessor.getSessionAttributes().get("userId");
            Long userId = null;
            
            if (userIdObj != null) {
                userId = Long.parseLong(userIdObj.toString());
            }
            
            if (userId != null) {
                System.out.println("[MessageController] WebSocket message from user " + userId + " to " + request.getReceiverId());
                messageService.sendMessage(request, userId);
            } else {
                System.out.println("[MessageController] WebSocket message received but userId not found in session");
            }
        } catch (Exception e) {
            System.out.println("[MessageController] Error in WebSocket send: " + e.getMessage());
            e.printStackTrace();
        }
    }

    @MessageMapping("/chat.typing")
    public void handleTypingViaWebSocket(@Payload com.socialmedia.social.dto.TypingRequest request,
                                         SimpMessageHeaderAccessor headerAccessor) {
        try {
            Object userIdObj = headerAccessor.getSessionAttributes().get("userId");
            Long userId = null;
            if (userIdObj != null) {
                userId = Long.parseLong(userIdObj.toString());
            }

            if (userId != null && request.getReceiverId() != null) {
                java.util.Map<String, Object> payload = new java.util.HashMap<>();
                payload.put("type", "typing");
                payload.put("fromUserId", userId);
                payload.put("toUserId", request.getReceiverId());
                payload.put("isTyping", request.getIsTyping() == Boolean.TRUE);
                payload.put("timestamp", java.time.LocalDateTime.now());

                // Forward typing event to the recipient's notifications queue
                try {
                    messagingTemplate.convertAndSendToUser(request.getReceiverId().toString(), "/queue/notifications", payload);
                } catch (Exception ex) {
                    System.out.println("[MessageController] Error forwarding typing event: " + ex.getMessage());
                }
            }
        } catch (Exception e) {
            System.out.println("[MessageController] Error handling typing via WebSocket: " + e.getMessage());
            e.printStackTrace();
        }
    }

    @MessageMapping("/call.signal")
    public void handleCallSignal(@Payload java.util.Map<String, Object> rawPayload,
                                 SimpMessageHeaderAccessor headerAccessor) {
        try {
            Object userIdObj = headerAccessor.getSessionAttributes().get("userId");
            Long userId = null;
            if (userIdObj != null) {
                userId = Long.parseLong(userIdObj.toString());
            }

            // Clients may send {type: 'CALL_INVITE', payload: {...}} or directly payload map
            java.util.Map<String, Object> payload = rawPayload;
            if (rawPayload != null && rawPayload.containsKey("payload") && rawPayload.get("payload") instanceof java.util.Map) {
                payload = (java.util.Map<String, Object>) rawPayload.get("payload");
            }

            Object toObj = payload.get("toUserId");
            Long toUserId = null;
            if (toObj != null) {
                try {
                    toUserId = Long.parseLong(toObj.toString());
                } catch (Exception e) {
                    System.out.println("[MessageController] Invalid toUserId in call.signal: " + toObj);
                }
            }

            if (toUserId != null) {
                if (userId != null) payload.put("fromUserId", userId);
                try {
                    messagingTemplate.convertAndSendToUser(toUserId.toString(), "/queue/notifications", rawPayload);
                    System.out.println("[MessageController] Forwarded call.signal to user " + toUserId + " payload=" + rawPayload);
                } catch (Exception ex) {
                    System.out.println("[MessageController] Error forwarding call signal: " + ex.getMessage());
                }
            } else {
                System.out.println("[MessageController] call.signal received without toUserId: " + rawPayload);
            }
        } catch (Exception e) {
            System.out.println("[MessageController] Error handling call.signal: " + e.getMessage());
            e.printStackTrace();
        }
    }
}
