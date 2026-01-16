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

    @PostMapping("/messages/conversation/{otherUserId}/restore")
    @ResponseBody
    public ResponseEntity<Void> restoreConversation(
            @PathVariable Long otherUserId,
            @RequestAttribute("userId") Long userId) {
        messageService.restoreConversation(userId, otherUserId);
        return ResponseEntity.ok().build();
    }

    @MessageMapping("/chat.send")
    public void sendMessageViaWebSocket(
            @Payload MessageRequest request,
            SimpMessageHeaderAccessor headerAccessor) {
        try {
            // Debug: Print incoming request
            System.out.println("\n[MessageController] ===== WEBSOCKET MESSAGE RECEIVED =====");
            if (request != null) {
                System.out.println("[MessageController] Request receiverId: " + request.getReceiverId());
                System.out.println("[MessageController] Request content: " + request.getContent());
                System.out.println("[MessageController] Request mediaUrl: " + request.getMediaUrl());
                System.out.println("[MessageController] Request clientMessageId: " + request.getClientMessageId());
            } else {
                System.out.println("[MessageController] Request is NULL!");
            }
            
            Object userIdObj = headerAccessor.getSessionAttributes().get("userId");
            Long userId = null;
            
            if (userIdObj != null) {
                userId = Long.parseLong(userIdObj.toString());
            }
            
            if (userId != null) {
                System.out.println("[MessageController] Sender userId: " + userId);
                System.out.println("[MessageController] Receiver userId (from request): " + (request != null ? request.getReceiverId() : "null"));
                
                if (request != null && request.getReceiverId() != null) {
                    messageService.sendMessage(request, userId);
                    System.out.println("[MessageController] ✅ Message sent to service");
                } else {
                    System.out.println("[MessageController] ❌ ERROR: receiverId is null in request!");
                }
            } else {
                System.out.println("[MessageController] ❌ ERROR: userId not found in session");
            }
            System.out.println("[MessageController] ===== END WEBSOCKET MESSAGE =====\n");
        } catch (Exception e) {
            System.out.println("[MessageController] ❌ Error in WebSocket send: " + e.getMessage());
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
                payload.put("timestamp", java.time.LocalDateTime.now(java.time.ZoneId.of("UTC")));

                // Forward typing event to the recipient's typing queue
                try {
                    messagingTemplate.convertAndSendToUser(request.getReceiverId().toString(), "/queue/typing", payload);
                } catch (Exception ex) {
                    System.out.println("[MessageController] Error forwarding typing event: " + ex.getMessage());
                }
            }
        } catch (Exception e) {
            System.out.println("[MessageController] Error handling typing via WebSocket: " + e.getMessage());
            e.printStackTrace();
        }
    }

    @MessageMapping("/chat.read")
    public void handleReadReceiptViaWebSocket(
            @Payload java.util.Map<String, Object> payload,
            SimpMessageHeaderAccessor headerAccessor) {
        try {
            System.out.println("\n[MessageController] ===== READ RECEIPT RECEIVED =====");
            
            Object userIdObj = headerAccessor.getSessionAttributes().get("userId");
            Long userId = null;
            if (userIdObj != null) {
                userId = Long.parseLong(userIdObj.toString());
            }
            
            if (userId == null) {
                System.out.println("[MessageController] ❌ ERROR: userId not found in session");
                return;
            }
            
            // Convert messageIds from Integer to Long (JSON deserializes numbers as Integer)
            @SuppressWarnings("unchecked")
            java.util.List<Object> messageIdsRaw = (java.util.List<Object>) payload.get("messageIds");
            java.util.List<Long> messageIds = new java.util.ArrayList<>();
            if (messageIdsRaw != null) {
                for (Object id : messageIdsRaw) {
                    if (id instanceof Number) {
                        messageIds.add(((Number) id).longValue());
                    }
                }
            }
            
            Long otherUserId = ((Number) payload.get("otherUserId")).longValue();
            
            System.out.println("[MessageController] Current userId: " + userId);
            System.out.println("[MessageController] Other userId: " + otherUserId);
            System.out.println("[MessageController] Message IDs to mark as read: " + (messageIds != null ? messageIds.size() : 0));
            
            if (messageIds != null && !messageIds.isEmpty()) {
                // Mark messages as read in the database
                messageService.markMessagesAsRead(messageIds, userId);
                System.out.println("[MessageController] ✅ Marked " + messageIds.size() + " messages as read");
                
                // Broadcast read receipt back to the sender
                java.util.Map<String, Object> readReceipt = new java.util.HashMap<>();
                readReceipt.put("type", "read_receipt");
                readReceipt.put("fromUserId", userId);
                readReceipt.put("toUserId", otherUserId);
                readReceipt.put("messageIds", messageIds);
                readReceipt.put("timestamp", java.time.Instant.now().toString());
                
                try {
                    messagingTemplate.convertAndSendToUser(
                        otherUserId.toString(), 
                        "/queue/read-receipts",  // ✅ FIXED: Send to read-receipts, not messages
                        readReceipt
                    );
                    System.out.println("[MessageController] ✅ Read receipt broadcasted to user " + otherUserId);
                } catch (Exception ex) {
                    System.out.println("[MessageController] ⚠️ Error broadcasting read receipt: " + ex.getMessage());
                }
            } else {
                System.out.println("[MessageController] ⚠️ No message IDs provided");
            }
            
            System.out.println("[MessageController] ===== END READ RECEIPT =====\n");
            
        } catch (Exception e) {
            System.out.println("[MessageController] ❌ Error handling read receipt: " + e.getMessage());
            e.printStackTrace();
        }
    }

}
