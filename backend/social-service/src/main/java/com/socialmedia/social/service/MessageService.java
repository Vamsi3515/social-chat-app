package com.socialmedia.social.service;

import com.socialmedia.social.dto.ConversationResponse;
import com.socialmedia.social.dto.MessageRequest;
import com.socialmedia.social.dto.MessageResponse;
import com.socialmedia.social.entity.Message;
import com.socialmedia.social.entity.UserProfile;
import com.socialmedia.social.repository.MessageRepository;
import com.socialmedia.social.repository.UserProfileRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class MessageService {

    private final MessageRepository messageRepository;
    private final UserProfileRepository userProfileRepository;
    private final SimpMessagingTemplate messagingTemplate;

    @Transactional
    public MessageResponse sendMessage(MessageRequest request, Long senderId) {
        Message message = new Message();
        message.setSenderId(senderId);
        message.setReceiverId(request.getReceiverId());
        message.setContent(request.getContent());
        message.setMediaUrl(request.getMediaUrl());
        
        Message savedMessage = messageRepository.save(message);
        
        MessageResponse response = mapToResponse(savedMessage);
        messagingTemplate.convertAndSendToUser(
            request.getReceiverId().toString(),
            "/queue/messages",
            response
        );
        
        return response;
    }

    @Transactional(readOnly = true)
    public Page<MessageResponse> getConversation(Long userId, Long otherUserId, Pageable pageable) {
        Page<Message> messages = messageRepository.findConversation(userId, otherUserId, pageable);
        return messages.map(this::mapToResponse);
    }

    @Transactional
    public void markAsRead(Long messageId, Long userId) {
        Message message = messageRepository.findById(messageId)
                .orElseThrow(() -> new RuntimeException("Message not found"));
        
        if (!message.getReceiverId().equals(userId)) {
            throw new RuntimeException("Unauthorized");
        }
        
        if (!message.getIsRead()) {
            message.setIsRead(true);
            message.setReadAt(LocalDateTime.now());
            messageRepository.save(message);
        }
    }

    @Transactional
    public void markConversationAsRead(Long userId, Long otherUserId) {
        List<Message> unreadMessages = messageRepository.findConversation(userId, otherUserId, Pageable.unpaged())
                .getContent().stream()
                .filter(m -> m.getReceiverId().equals(userId) && !m.getIsRead())
                .collect(Collectors.toList());
        
        for (Message message : unreadMessages) {
            message.setIsRead(true);
            message.setReadAt(LocalDateTime.now());
        }
        
        if (!unreadMessages.isEmpty()) {
            messageRepository.saveAll(unreadMessages);
        }
    }

    @Transactional(readOnly = true)
    public Long getUnreadCount(Long userId) {
        return messageRepository.countByReceiverIdAndIsReadFalse(userId);
    }

    @Transactional(readOnly = true)
    public List<MessageResponse> getUnreadMessages(Long userId) {
        List<Message> messages = messageRepository.findUnreadMessages(userId);
        return messages.stream()
                .map(this::mapToResponse)
                .collect(Collectors.toList());
    }

    @Transactional(readOnly = true)
    public List<ConversationResponse> getConversations(Long userId) {
        List<Long> conversationPartners = messageRepository.findConversationPartners(userId);
        List<ConversationResponse> conversations = new ArrayList<>();
        
        for (Long partnerId : conversationPartners) {
            UserProfile partner = userProfileRepository.findByUserId(partnerId).orElse(null);
            if (partner == null) continue;
            
            Message lastMessage = messageRepository.findLastMessageBetween(userId, partnerId);
            if (lastMessage == null) continue;
            
            Long unreadCount = messageRepository.countUnreadMessagesBetween(userId, partnerId);
            
            ConversationResponse conversation = new ConversationResponse();
            conversation.setUserId(partnerId);
            conversation.setUsername(partner.getUsername());
            conversation.setFullName(partner.getFullName());
            conversation.setProfilePictureUrl(partner.getProfilePictureUrl());
            conversation.setIsVerified(partner.getIsVerified());
            conversation.setLastMessageContent(lastMessage.getContent());
            conversation.setLastMessageMediaUrl(lastMessage.getMediaUrl());
            conversation.setLastMessageTime(lastMessage.getCreatedAt());
            conversation.setUnreadCount(unreadCount);
            conversation.setIsLastMessageFromMe(lastMessage.getSenderId().equals(userId));
            
            conversations.add(conversation);
        }
        
        // Sort by last message time, newest first
        conversations.sort((a, b) -> b.getLastMessageTime().compareTo(a.getLastMessageTime()));
        
        return conversations;
    }

    private MessageResponse mapToResponse(Message message) {
        MessageResponse response = new MessageResponse();
        response.setId(message.getId());
        response.setSenderId(message.getSenderId());
        response.setReceiverId(message.getReceiverId());
        response.setContent(message.getContent());
        response.setMediaUrl(message.getMediaUrl());
        response.setIsRead(message.getIsRead());
        response.setReadAt(message.getReadAt());
        response.setCreatedAt(message.getCreatedAt());
        return response;
    }

    @Transactional
    public void deleteConversation(Long userId, Long otherUserId) {
        messageRepository.deleteConversationBetween(userId, otherUserId);
    }
}
