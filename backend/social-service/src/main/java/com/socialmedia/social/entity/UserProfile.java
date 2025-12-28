package com.socialmedia.social.entity;

import jakarta.persistence.*;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Entity
@Table(name = "users")
@Data
@NoArgsConstructor
@AllArgsConstructor
public class UserProfile {
    
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    
    // userId maps to the same id field (not a separate column)
    @Transient
    private Long userId;
    
    @Column(name = "username", nullable = false, unique = true, length = 50)
    private String username;
    
    @Column(name = "full_name", length = 100)
    private String fullName;
    
    @Column(name = "email", nullable = false, unique = true)
    private String email;
    
    @Column(name = "bio", length = 500)
    private String bio;
    
    @Column(name = "profile_picture", length = 255)
    private String profilePictureUrl;
    
    @Column(name = "cover_photo", length = 255)
    private String coverPhotoUrl;
    
    @Column(name = "location", length = 100)
    private String location;
    
    @Column(name = "website", length = 255)
    private String website;
    
    @Column(name = "date_of_birth")
    private LocalDate dateOfBirth;
    
    @Column(name = "is_private", nullable = false)
    private Boolean isPrivate = false;
    
    @Column(name = "is_verified", nullable = false)
    private Boolean isVerified = false;

    @Column(name = "show_read_receipts", nullable = false)
    private Boolean showReadReceipts = true;

    @Column(name = "show_activity_status", nullable = false)
    private Boolean showActivityStatus = true;
    
    @Column(name = "is_online", nullable = false)
    private Boolean isOnline = false;
    
    @Column(name = "last_seen_at")
    private LocalDateTime lastSeenAt;
    
    @CreationTimestamp
    @Column(name = "created_at", nullable = false, updatable = false)
    private LocalDateTime createdAt;
    
    @UpdateTimestamp
    @Column(name = "updated_at")
    private LocalDateTime updatedAt;
    
    // Getter for userId returns id
    public Long getUserId() {
        return this.id;
    }
    
    // Setter for userId sets id
    public void setUserId(Long userId) {
        this.id = userId;
    }
}
