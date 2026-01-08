package com.socialmedia.social.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;

@Data
@NoArgsConstructor
@AllArgsConstructor
public class MessageResponse {
    private Long id;
    private Long senderId;
    private String senderName;
    private String senderProfilePictureUrl;
    private Long receiverId;
    private String content;
    private String mediaUrl;
    private Boolean isRead;
    private LocalDateTime readAt;
    private LocalDateTime createdAt;
    private String clientMessageId;  // ← Echo back client's optimistic ID for reconciliation
    private String status;  // "sending", "sent", or "read"
}

