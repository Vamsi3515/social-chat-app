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
        Long userId = (Long) headerAccessor.getSessionAttributes().get("userId");
        if (userId != null) {
            messageService.sendMessage(request, userId);
        }
    }
}
