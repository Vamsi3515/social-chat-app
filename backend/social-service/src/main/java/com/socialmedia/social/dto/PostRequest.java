package com.socialmedia.social.dto;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.util.ArrayList;
import java.util.List;

@Data
public class PostRequest {
    
    @Size(max = 5000, message = "Content cannot exceed 5000 characters")
    private String content;
    
    private List<String> imageUrls = new ArrayList<>();
    
    private Boolean isPublic = true;
    
    @AssertTrue(message = "Post must have either content or images")
    private boolean isValid() {
        boolean hasContent = content != null && !content.trim().isEmpty();
        boolean hasImages = imageUrls != null && !imageUrls.isEmpty();
        return hasContent || hasImages;
    }
}
