package com.socialmedia.social.service;

import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.Message;
import com.google.firebase.messaging.Notification;
import com.socialmedia.social.entity.User;
import com.socialmedia.social.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Firebase Cloud Messaging Service
 * Sends push notifications to mobile devices
 * Handles all notification types: messages, likes, comments, mentions, calls, follows
 */
@Service
@RequiredArgsConstructor
@Slf4j
public class FCMService {

    private final UserRepository userRepository;

    /**
     * Save user's FCM token
     * Called when user opens app - token is sent from mobile app
     */
    public void saveFCMToken(Long userId, String token) {
        try {
            User user = userRepository.findById(userId)
                    .orElseThrow(() -> new RuntimeException("User not found"));

            if (!token.equals(user.getFcmToken())) {
                user.setFcmToken(token);
                userRepository.save(user);
                log.info("[FCM] ✅ FCM token saved for user {}: {}...", userId, token.substring(0, Math.min(20, token.length())));
            }
        } catch (Exception e) {
            log.error("[FCM] ❌ Error saving FCM token for user {}: {}", userId, e.getMessage());
        }
    }

    /**
     * Send notification to single user
     */
    public boolean sendNotificationToUser(Long userId, String title, String body, Map<String, String> data) {
        try {
            User user = userRepository.findById(userId).orElse(null);

            if (user == null || user.getFcmToken() == null || user.getFcmToken().isEmpty()) {
                log.warn("[FCM] ⚠️ No FCM token for user {}", userId);
                return false;
            }

            return sendNotificationToToken(user.getFcmToken(), title, body, data);
        } catch (Exception e) {
            log.error("[FCM] ❌ Error sending notification to user {}: {}", userId, e.getMessage());
            return false;
        }
    }

    /**
     * Send notification to multiple users
     */
    public void sendNotificationToMultipleUsers(List<Long> userIds, String title, String body, Map<String, String> data) {
        for (Long userId : userIds) {
            sendNotificationToUser(userId, title, body, data);
        }
    }

    /**
     * Send notification using FCM token
     */
    private boolean sendNotificationToToken(String token, String title, String body, Map<String, String> data) {
        try {
            Map<String, String> notificationData = data != null ? new HashMap<>(data) : new HashMap<>();

            Message message = Message.builder()
                    .setToken(token)
                    .setNotification(Notification.builder()
                            .setTitle(title)
                            .setBody(body)
                            .build())
                    .putAllData(notificationData)
                    .build();

            String response = FirebaseMessaging.getInstance().send(message);
            log.info("[FCM] ✅ Notification sent: {}", response);
            return true;
        } catch (Exception e) {
            log.error("[FCM] ❌ Error sending notification: {}", e.getMessage());
            return false;
        }
    }

    // =====================================================
    // TRIGGER FUNCTIONS - Call these in your API endpoints
    // =====================================================

    /**
     * TRIGGER: New message received
     * Call this in MessageController.sendMessage()
     */
    public void onNewMessage(Long senderId, Long recipientId, String messagePreview) {
        try {
            User sender = userRepository.findById(senderId).orElse(null);
            if (sender == null) return;

            String senderName = sender.getUsername();
            String preview = messagePreview.length() > 50 
                    ? messagePreview.substring(0, 50) + "..." 
                    : messagePreview;

            Map<String, String> data = new HashMap<>();
            data.put("type", "chat");
            data.put("senderId", senderId.toString());

            sendNotificationToUser(
                    recipientId,
                    "📬 New Message",
                    senderName + ": " + preview,
                    data
            );

            log.info("[FCM] 📬 Chat notification sent to user {}", recipientId);
        } catch (Exception e) {
            log.error("[FCM] Error in onNewMessage: {}", e.getMessage());
        }
    }

    /**
     * TRIGGER: Post liked
     * Call this in LikeController.likePost()
     */
    public void onPostLiked(Long postOwnerId, Long likerUserId, Long postId) {
        try {
            User liker = userRepository.findById(likerUserId).orElse(null);
            if (liker == null) return;

            Map<String, String> data = new HashMap<>();
            data.put("type", "like");
            data.put("postId", postId.toString());
            data.put("userId", likerUserId.toString());

            sendNotificationToUser(
                    postOwnerId,
                    "❤️ Post Liked",
                    liker.getUsername() + " liked your post",
                    data
            );

            log.info("[FCM] ❤️ Like notification sent to user {}", postOwnerId);
        } catch (Exception e) {
            log.error("[FCM] Error in onPostLiked: {}", e.getMessage());
        }
    }

    /**
     * TRIGGER: Comment on post
     * Call this in CommentController.createComment()
     */
    public void onPostCommented(Long postOwnerId, Long commenterUserId, Long postId, String commentContent) {
        try {
            User commenter = userRepository.findById(commenterUserId).orElse(null);
            if (commenter == null) return;

            String preview = commentContent.length() > 50 
                    ? commentContent.substring(0, 50) + "..." 
                    : commentContent;

            Map<String, String> data = new HashMap<>();
            data.put("type", "comment");
            data.put("postId", postId.toString());
            data.put("userId", commenterUserId.toString());

            sendNotificationToUser(
                    postOwnerId,
                    "💬 New Comment",
                    commenter.getUsername() + ": " + preview,
                    data
            );

            log.info("[FCM] 💬 Comment notification sent to user {}", postOwnerId);
        } catch (Exception e) {
            log.error("[FCM] Error in onPostCommented: {}", e.getMessage());
        }
    }

    /**
     * TRIGGER: User mentioned
     * Call this in NotificationController.sendMentionNotifications()
     */
    public void onUserMentioned(List<Long> mentionedUserIds, Long mentionerUserId, Long postId, String postContent) {
        try {
            User mentioner = userRepository.findById(mentionerUserId).orElse(null);
            if (mentioner == null) return;

            String preview = postContent.length() > 50 
                    ? postContent.substring(0, 50) + "..." 
                    : postContent;

            Map<String, String> data = new HashMap<>();
            data.put("type", "mention");
            data.put("postId", postId.toString());
            data.put("userId", mentionerUserId.toString());

            for (Long userId : mentionedUserIds) {
                sendNotificationToUser(
                        userId,
                        "@ You were mentioned",
                        mentioner.getUsername() + " mentioned you",
                        data
                );
            }

            log.info("[FCM] @ Mention notification sent to {} users", mentionedUserIds.size());
        } catch (Exception e) {
            log.error("[FCM] Error in onUserMentioned: {}", e.getMessage());
        }
    }

    /**
     * TRIGGER: User followed
     * Call this in FollowerController.followUser()
     */
    public void onUserFollowed(Long followedUserId, Long followerUserId) {
        try {
            User follower = userRepository.findById(followerUserId).orElse(null);
            if (follower == null) return;

            Map<String, String> data = new HashMap<>();
            data.put("type", "follow");
            data.put("userId", followerUserId.toString());

            sendNotificationToUser(
                    followedUserId,
                    "👤 New Follower",
                    follower.getUsername() + " started following you",
                    data
            );

            log.info("[FCM] 👤 Follow notification sent to user {}", followedUserId);
        } catch (Exception e) {
            log.error("[FCM] Error in onUserFollowed: {}", e.getMessage());
        }
    }

    /**
     * TRIGGER: Incoming call
     * Call this in CallSignalingController.initiateCall()
     */
    public void onIncomingCall(Long recipientUserId, Long callerUserId, String channelId) {
        try {
            User caller = userRepository.findById(callerUserId).orElse(null);
            if (caller == null) return;

            Map<String, String> data = new HashMap<>();
            data.put("type", "call");
            data.put("callerId", callerUserId.toString());
            data.put("channelId", channelId);
            data.put("action", "INCOMING_CALL");

            sendNotificationToUser(
                    recipientUserId,
                    "📞 Incoming Call",
                    caller.getUsername() + " is calling...",
                    data
            );

            log.info("[FCM] 📞 Call notification sent to user {}", recipientUserId);
        } catch (Exception e) {
            log.error("[FCM] Error in onIncomingCall: {}", e.getMessage());
        }
    }

    /**
     * TRIGGER: Follow request received
     * Call this in FollowRequestController.sendFollowRequest()
     */
    public void onFollowRequestReceived(Long receiverUserId, Long requesterUserId) {
        try {
            User requester = userRepository.findById(requesterUserId).orElse(null);
            if (requester == null) return;

            Map<String, String> data = new HashMap<>();
            data.put("type", "follow_request");
            data.put("userId", requesterUserId.toString());

            sendNotificationToUser(
                    receiverUserId,
                    "👥 Follow Request",
                    requester.getUsername() + " sent you a follow request",
                    data
            );

            log.info("[FCM] 👥 Follow request notification sent to user {}", receiverUserId);
        } catch (Exception e) {
            log.error("[FCM] Error in onFollowRequestReceived: {}", e.getMessage());
        }
    }
}
