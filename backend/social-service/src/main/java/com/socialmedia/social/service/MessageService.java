package com.socialmedia.social.service;

import com.socialmedia.social.dto.ConversationResponse;
import com.socialmedia.social.dto.MessageRequest;
import com.socialmedia.social.dto.MessageResponse;
import com.socialmedia.social.entity.ChatDeletion;
import com.socialmedia.social.entity.Message;
import com.socialmedia.social.entity.UserProfile;
import com.socialmedia.social.repository.ChatDeletionRepository;
import com.socialmedia.social.repository.MessageRepository;
import com.socialmedia.social.repository.UserProfileRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class MessageService {

    private final MessageRepository messageRepository;
    private final UserProfileRepository userProfileRepository;
    private final ChatDeletionRepository chatDeletionRepository;
    private final SimpMessagingTemplate messagingTemplate;
    private final FCMService fcmService;
    private final BlockService blockService;
    
    @Value("${aws.s3.bucket-name:social-media-gidut-54513}")
    private String bucketName;

    @Value("${aws.s3.region:us-east-1}")
    private String region;

    @Transactional
    public MessageResponse sendMessage(MessageRequest request, Long senderId) {
        // ✅ BLOCKING FIX: Check if either user has blocked the other
        if (blockService.isEitherBlocked(senderId, request.getReceiverId())) {
            throw new RuntimeException("Cannot send message to this user");
        }
        
        Message message = new Message();
        message.setSenderId(senderId);
        message.setReceiverId(request.getReceiverId());
        message.setContent(request.getContent());
        message.setMediaUrl(request.getMediaUrl());
        message.setClientMessageId(request.getClientMessageId());
        
        System.out.println("[MessageService] 💾 SAVING MESSAGE:");
        System.out.println("[MessageService]    ├─ senderId: " + senderId);
        System.out.println("[MessageService]    ├─ receiverId: " + request.getReceiverId());
        System.out.println("[MessageService]    ├─ content: " + request.getContent());
        System.out.println("[MessageService]    └─ mediaUrl: " + request.getMediaUrl());
        
        // Get sender details for the response
        UserProfile sender = userProfileRepository.findByUserId(senderId).orElse(null);
        
        Message savedMessage = messageRepository.save(message);
        
        System.out.println("[MessageService] ✅ MESSAGE SAVED with id=" + savedMessage.getId() + ", mediaUrl=" + savedMessage.getMediaUrl());
        
        MessageResponse response = mapToResponse(savedMessage);
        
        // Add sender details if available
        if (sender != null) {
            response.setSenderName(sender.getUsername());
            response.setSenderProfilePictureUrl(sender.getProfilePictureUrl());
        }
        
        // Send MESSAGE_RECEIVED confirmation to SENDER so client can replace optimistic message
        try {
            System.out.println("[MessageService] 📤 SENDING CONFIRMATION TO SENDER:");
            System.out.println("[MessageService]    ├─ senderId: " + senderId);
            System.out.println("[MessageService]    ├─ destination: /user/" + senderId + "/queue/messages");
            System.out.println("[MessageService]    └─ Attempting convertAndSendToUser...");
            
            messagingTemplate.convertAndSendToUser(
                senderId.toString(),
                "/queue/messages",
                response
            );
            System.out.println("[MessageService] ✅ Confirmation sent to sender successfully");
        } catch (Exception e) {
            System.out.println("[MessageService] ❌ Error sending confirmation to sender: " + e.getMessage());
            e.printStackTrace();
        }
        
        // Send message to RECIPIENT via WebSocket
        try {
            System.out.println("[MessageService] 📤 SENDING MESSAGE TO RECEIVER:");
            System.out.println("[MessageService]    ├─ receiverId: " + request.getReceiverId());
            System.out.println("[MessageService]    ├─ receiverId type: " + request.getReceiverId().getClass().getSimpleName());
            System.out.println("[MessageService]    ├─ receiverId.toString(): " + request.getReceiverId().toString());
            System.out.println("[MessageService]    ├─ destination: /user/" + request.getReceiverId().toString() + "/queue/messages");
            System.out.println("[MessageService]    └─ Attempting convertAndSendToUser...");
            
            messagingTemplate.convertAndSendToUser(
                request.getReceiverId().toString(),
                "/queue/messages",
                response
            );
            System.out.println("[MessageService] ✅ Message sent to receiver successfully (no exception thrown)");
            System.out.println("[MessageService]    NOTE: If receiver doesn't see callback, Spring had no session for userId=" + request.getReceiverId());
            
            // Send FCM notification for new message
            try {
                // Fix: Correct argument order is (senderId, recipientId, content)
                fcmService.onNewMessage(senderId, request.getReceiverId(), request.getContent());
            } catch (Exception e) {
                System.out.println("[MessageService] ⚠️ FCM error for new message: " + e.getMessage());
            }
        } catch (Exception e) {
            System.out.println("[MessageService] ❌ Error sending via WebSocket: " + e.getMessage());
            e.printStackTrace();
        }

        // Send a new conversation notification if this is the first message
        // ✅ PRODUCTION FIX: Notify recipient about new conversation so UI auto-refreshes
        try {
            // Check if recipient has deleted this conversation, if so restore it
            if (chatDeletionRepository.hasUserDeletedConversation(request.getReceiverId(), senderId)) {
                restoreConversation(request.getReceiverId(), senderId);
                System.out.println("[MessageService] ✅ Auto-restored conversation for recipient " + request.getReceiverId());
            }
            
            // Send notification about new/existing conversation to trigger UI refresh
            java.util.Map<String, Object> conversationNotification = new java.util.HashMap<>();
            conversationNotification.put("type", "new_conversation");
            conversationNotification.put("senderId", senderId);  // ✅ CRITICAL: Include senderId so frontend knows who messaged
            conversationNotification.put("userId", senderId);  // For backward compatibility
            conversationNotification.put("username", sender != null ? sender.getUsername() : "Unknown");
            conversationNotification.put("profilePictureUrl", sender != null ? sender.getProfilePictureUrl() : null);
            conversationNotification.put("message", request.getContent());
            conversationNotification.put("timestamp", java.time.LocalDateTime.now(ZoneId.of("UTC")).toString());
            
            messagingTemplate.convertAndSendToUser(
                request.getReceiverId().toString(),
                "/queue/notifications",
                conversationNotification
            );
            System.out.println("[MessageService] ✅ New conversation notification sent to user " + request.getReceiverId());
            System.out.println("[MessageService]    └─ Notification: senderId=" + senderId + ", username=" + (sender != null ? sender.getUsername() : "Unknown"));
        } catch (Exception e) {
            System.out.println("[MessageService] ⚠️ Error sending conversation notification: " + e.getMessage());
            e.printStackTrace();
        }
        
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
            // ✅ Set readAt timestamp in UTC
            message.setReadAt(LocalDateTime.now(ZoneId.of("UTC")));
            messageRepository.save(message);

            // Notify the original sender that this message was read
            try {
                java.util.Map<String, Object> payload = new java.util.HashMap<>();
                payload.put("type", "read_receipt");
                payload.put("messageIds", java.util.List.of(message.getId()));
                payload.put("fromUserId", userId);
                payload.put("toUserId", message.getSenderId());
                payload.put("timestamp", LocalDateTime.now(ZoneId.of("UTC")));
                messagingTemplate.convertAndSendToUser(
                        message.getSenderId().toString(),
                        "/queue/notifications",
                        payload
                );
            } catch (Exception e) {
                System.out.println("[MessageService] Error sending read receipt notification: " + e.getMessage());
            }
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
            // ✅ Set readAt timestamp in UTC
            message.setReadAt(LocalDateTime.now(ZoneId.of("UTC")));
        }
        
        if (!unreadMessages.isEmpty()) {
            messageRepository.saveAll(unreadMessages);

            // Notify the other participant that messages were read
            try {
                java.util.Map<String, Object> payload = new java.util.HashMap<>();
                payload.put("type", "read_receipt");  // Match frontend handler expectation
                payload.put("messageIds", unreadMessages.stream().map(Message::getId).collect(java.util.stream.Collectors.toList()));
                payload.put("fromUserId", userId);
                payload.put("toUserId", otherUserId);
                payload.put("timestamp", LocalDateTime.now(ZoneId.of("UTC")));
                messagingTemplate.convertAndSendToUser(
                        otherUserId.toString(),
                        "/queue/notifications",
                        payload
                );
                System.out.println("[MessageService] Sent read receipts to /user/" + otherUserId + "/queue/notifications");
            } catch (Exception e) {
                System.out.println("[MessageService] Error sending read receipts: " + e.getMessage());
            }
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
            // Check if this conversation has been deleted by the current user
            if (chatDeletionRepository.hasUserDeletedConversation(userId, partnerId)) {
                continue; // Skip this conversation
            }
            
            UserProfile partner = userProfileRepository.findByUserId(partnerId).orElse(null);
            if (partner == null) continue;
            
            Message lastMessage = messageRepository.findLastMessageBetween(userId, partnerId);
            if (lastMessage == null) continue;
            
            Long unreadCount = messageRepository.countUnreadMessagesBetween(userId, partnerId);
            
            ConversationResponse conversation = new ConversationResponse();
            conversation.setUserId(partnerId);
            conversation.setUsername(partner.getUsername());
            conversation.setFullName(partner.getFullName());
            
            // Construct full S3 URL for profile picture
            String profilePictureUrl = partner.getProfilePictureUrl();
            if (profilePictureUrl != null && !profilePictureUrl.isEmpty()) {
                // Only construct URL if it's not already a full URL
                if (!profilePictureUrl.startsWith("http://") && !profilePictureUrl.startsWith("https://")) {
                    profilePictureUrl = String.format("https://%s.s3.%s.amazonaws.com/%s", 
                        bucketName, region, profilePictureUrl);
                }
            }
            conversation.setProfilePictureUrl(profilePictureUrl);
            conversation.setIsVerified(partner.getIsVerified());
            conversation.setLastMessageContent(lastMessage.getContent());
            conversation.setLastMessageMediaUrl(lastMessage.getMediaUrl());
            conversation.setLastMessageTime(lastMessage.getCreatedAt());
            conversation.setUnreadCount(unreadCount);
            conversation.setIsLastMessageFromMe(lastMessage.getSenderId().equals(userId));
            conversation.setIsOnline(partner.getIsOnline() != null && partner.getIsOnline());
            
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
        response.setReceiverId(message.getReceiverId());  // ← Verify always set from message entity
        response.setContent(message.getContent());
        
        // Construct full S3 URL for media if present
        String mediaUrl = message.getMediaUrl();
        if (mediaUrl != null && !mediaUrl.isEmpty() && !mediaUrl.startsWith("http")) {
            mediaUrl = String.format("https://%s.s3.%s.amazonaws.com/%s", 
                bucketName, region, mediaUrl);
        }
        response.setMediaUrl(mediaUrl);
        
        response.setIsRead(message.getIsRead());
        response.setReadAt(message.getReadAt());
        response.setCreatedAt(message.getCreatedAt());
        response.setClientMessageId(message.getClientMessageId());  // ← Echo back client ID for reconciliation
        
        // Set explicit status for frontend
        String status = message.getIsRead() ? "read" : "sent";
        response.setStatus(status);
        System.out.println("[MessageService] 📤 Setting status in response: " + status + " (isRead=" + message.getIsRead() + ", id=" + message.getId() + ")");
        
        // Fetch sender details
        try {
            UserProfile sender = userProfileRepository.findByUserId(message.getSenderId()).orElse(null);
            if (sender != null) {
                response.setSenderName(sender.getUsername());
                
                // Construct full S3 URL for sender profile picture
                String senderProfilePic = sender.getProfilePictureUrl();
                if (senderProfilePic != null && !senderProfilePic.isEmpty()) {
                    if (!senderProfilePic.startsWith("http://") && !senderProfilePic.startsWith("https://")) {
                        senderProfilePic = String.format("https://%s.s3.%s.amazonaws.com/%s", 
                            bucketName, region, senderProfilePic);
                    }
                }
                response.setSenderProfilePictureUrl(senderProfilePic);
            } else {
                response.setSenderName("Unknown");
                response.setSenderProfilePictureUrl(null);
            }
        } catch (Exception e) {
            System.out.println("[MessageService] Error fetching sender details: " + e.getMessage());
            response.setSenderName("Unknown");
            response.setSenderProfilePictureUrl(null);
        }
        
        return response;
    }

    @Transactional
    public void deleteConversation(Long userId, Long otherUserId) {
        // Instead of deleting messages, create a chat deletion record
        ChatDeletion deletion = new ChatDeletion();
        deletion.setUserId(userId);
        deletion.setOtherUserId(otherUserId);
        
        try {
            chatDeletionRepository.save(deletion);
            System.out.println("[MessageService] Conversation deleted for user " + userId + " with user " + otherUserId);
        } catch (Exception e) {
            System.out.println("[MessageService] Error recording chat deletion: " + e.getMessage());
            // Even if recording fails, don't fail the operation
        }
    }

    @Transactional
    public void restoreConversation(Long userId, Long otherUserId) {
        // Remove the deletion record to restore the conversation
        try {
            java.util.Optional<ChatDeletion> deletion = chatDeletionRepository.findByUserIdAndOtherUserId(userId, otherUserId);
            if (deletion.isPresent()) {
                chatDeletionRepository.delete(deletion.get());
                System.out.println("[MessageService] Conversation restored for user " + userId + " with user " + otherUserId);
            }
        } catch (Exception e) {
            System.out.println("[MessageService] Error restoring conversation: " + e.getMessage());
        }
    }

    @Transactional
    public void markMessagesAsRead(List<Long> messageIds, Long readBy) {
        if (messageIds == null || messageIds.isEmpty()) {
            System.out.println("[MessageService] ⚠️ No message IDs provided for marking as read");
            return;
        }
        
        // Validate input
        if (readBy == null || readBy <= 0) {
            System.out.println("[MessageService] ❌ Invalid readBy userId: " + readBy);
            return;
        }
        
        System.out.println("[MessageService] 📖 Marking " + messageIds.size() + " messages as read by user " + readBy);
        
        try {
            // Fetch all messages by IDs
            List<Message> messages = messageRepository.findAllById(messageIds);
            System.out.println("[MessageService] 📖 Found " + messages.size() + " messages in database");
            
            int markedCount = 0;
            for (Message msg : messages) {
                // Only mark as read if the current user is the receiver
                if (msg.getReceiverId().equals(readBy) && msg.getReadAt() == null) {
                    msg.setReadAt(LocalDateTime.now(ZoneId.of("UTC")));
                    messageRepository.save(msg);
                    markedCount++;
                }
            }
            
            System.out.println("[MessageService] ✅ Marked " + markedCount + " messages as read for user " + readBy);
            
        } catch (Exception e) {
            System.out.println("[MessageService] ❌ Error marking messages as read: " + e.getMessage());
            e.printStackTrace();
        }
    }
}
