package com.socialmedia.social.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;
import java.util.List;

@Data
@NoArgsConstructor
@AllArgsConstructor
public class PostResponse {
    private Long id;
    private Long userId;
    private String content;
    private List<String> imageUrls;
    private Boolean isPublic;
    private Integer likesCount;
    private Integer commentsCount;
    private Integer sharesCount;
    private Integer savesCount;
    private String authorName;
    private String authorProfilePictureUrl;
    private Boolean isLikedByCurrentUser;
    private Boolean isSavedByCurrentUser;
    private LocalDateTime createdAt;
    private LocalDateTime updatedAt;
    private List<com.socialmedia.social.entity.UserProfile> sampleLikers;
}
