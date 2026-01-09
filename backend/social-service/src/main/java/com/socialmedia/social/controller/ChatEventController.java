package com.socialmedia.social.controller;

import com.socialmedia.social.dto.ChatMessageDto;
import com.socialmedia.social.dto.ChatTypingDto;
import com.socialmedia.social.dto.ChatReadDto;
import com.socialmedia.social.entity.Message;
import com.socialmedia.social.repository.MessageRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.time.ZoneId;

@Controller
@RequiredArgsConstructor
public class ChatEventController {

    private final SimpMessagingTemplate messagingTemplate;
    private final MessageRepository messageRepository;

    /**
     * Handle incoming MESSAGE_SEND events from clients and broadcast MESSAGE_RECEIVED.
     * Delivery does not depend on REST and broadcast happens immediately. Saving is done after.
     */
    @MessageMapping("/message.send")
    @Transactional
    public void handleMessageSend(@Payload ChatMessageDto payload) {
        try {
            System.out.println("[CHAT] MESSAGE_SEND payload.chatId=" + payload.getChatId()
                    + " sender=" + payload.getSenderId() + " messageId=" + payload.getMessageId());

            // Build MESSAGE_RECEIVED payload (same fields, type set)
            ChatMessageDto out = new ChatMessageDto();
            out.setType("MESSAGE_RECEIVED");
            out.setChatId(payload.getChatId());
            out.setSenderId(payload.getSenderId());
            out.setReceiverId(payload.getReceiverId());
            out.setContent(payload.getContent());
            out.setMessageId(payload.getMessageId());
            out.setTimestamp(payload.getTimestamp() != null ? payload.getTimestamp() : LocalDateTime.now());

            // Broadcast immediately to /topic/chat/{chatId}
            String dest = "/topic/chat/" + payload.getChatId();
            messagingTemplate.convertAndSend(dest, out);
            System.out.println("[CHAT] MESSAGE_RECEIVED broadcast to " + dest + " messageId=" + out.getMessageId());

            // Persist message to DB (after broadcasting)
            try {
                Message m = new Message();
                m.setSenderId(payload.getSenderId());
                m.setReceiverId(payload.getReceiverId());
                m.setContent(payload.getContent() == null ? "" : payload.getContent());
                // store clientMessageId if present so we can correlate optimistic messages
                m.setClientMessageId(payload.getMessageId());
                // mediaUrl is not part of this contract right now; ignore
                Message saved = messageRepository.save(m);
                System.out.println("[CHAT] MESSAGE_SAVED id=" + saved.getId());
            } catch (Exception e) {
                System.out.println("[CHAT] MESSAGE_SAVED failed: " + e.getMessage());
            }

        } catch (Exception e) {
            System.out.println("[CHAT] MESSAGE_SEND handler error: " + e.getMessage());
        }
    }

    /**
     * Typing start: broadcast TYPING_START to /topic/chat/{chatId}
     * No persistence.
     */
    @MessageMapping("/typing.start")
    public void handleTypingStart(@Payload ChatTypingDto payload) {
        try {
            System.out.println("[TYPING] START chatId=" + payload.getChatId() + " user=" + payload.getUserId());
            payload.setType("TYPING_START");
            String dest = "/topic/chat/" + payload.getChatId();
            messagingTemplate.convertAndSend(dest, payload);
            System.out.println("[TYPING] START broadcast to " + dest + " user=" + payload.getUserId());
        } catch (Exception e) {
            System.out.println("[TYPING] START handler error: " + e.getMessage());
        }
    }

    /**
     * Typing stop: broadcast TYPING_STOP to /topic/chat/{chatId}
     * No persistence.
     */
    @MessageMapping("/typing.stop")
    public void handleTypingStop(@Payload ChatTypingDto payload) {
        try {
            System.out.println("[TYPING] STOP chatId=" + payload.getChatId() + " user=" + payload.getUserId());
            payload.setType("TYPING_STOP");
            String dest = "/topic/chat/" + payload.getChatId();
            messagingTemplate.convertAndSend(dest, payload);
            System.out.println("[TYPING] STOP broadcast to " + dest + " user=" + payload.getUserId());
        } catch (Exception e) {
            System.out.println("[TYPING] STOP handler error: " + e.getMessage());
        }
    }

    /**
     * Message read: broadcast MESSAGE_READ to /topic/chat/{chatId} then persist read flags.
     * DB update happens after broadcast and does not affect delivery.
     */
    @MessageMapping("/message.read")
    @Transactional
    public void handleMessageRead(@Payload ChatReadDto payload) {
        try {
            System.out.println("[READ] MESSAGE_READ chatId=" + payload.getChatId() + " reader=" + payload.getReaderId());
            payload.setType("MESSAGE_READ");
            String dest = "/topic/chat/" + payload.getChatId();
            messagingTemplate.convertAndSend(dest, payload);
            System.out.println("[READ] MESSAGE_READ broadcast to " + dest + " reader=" + payload.getReaderId());

            // Persist read state after broadcasting
            try {
                final java.time.LocalDateTime now = java.time.LocalDateTime.now(ZoneId.of("UTC"));
                if (payload.getMessageIds() != null && !payload.getMessageIds().isEmpty()) {
                    messageRepository.markMessagesReadByIds(payload.getMessageIds(), now);
                    System.out.println("[READ] MESSAGE_READ saved for ids=" + payload.getMessageIds());
                }
                if (payload.getClientMessageIds() != null && !payload.getClientMessageIds().isEmpty()) {
                    messageRepository.markMessagesReadByClientIds(payload.getClientMessageIds(), now);
                    System.out.println("[READ] MESSAGE_READ saved for clientIds=" + payload.getClientMessageIds());
                }
            } catch (Exception e) {
                System.out.println("[READ] MESSAGE_READ persist failed: " + e.getMessage());
            }
        } catch (Exception e) {
            System.out.println("[READ] MESSAGE_READ handler error: " + e.getMessage());
        }
    }
}
