package com.socialmedia.social.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;

@Data
@NoArgsConstructor
@AllArgsConstructor
public class ConversationResponse {
    private Long userId;
    private String username;
    private String fullName;
    private String profilePictureUrl;
    private Boolean isVerified;
    private String lastMessageContent;
    private String lastMessageMediaUrl;
    private LocalDateTime lastMessageTime;
    private Long unreadCount;
    private Boolean isLastMessageFromMe;
    private Boolean isOnline;
}
