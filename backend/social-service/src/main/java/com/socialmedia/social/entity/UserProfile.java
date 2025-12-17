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
    
    // These fields are in user_profile_extensions table (not mapped here)
    @Transient
    private String coverPhotoUrl;
    
    @Transient
    private String location;
    
    @Transient
    private String website;
    
    @Transient
    private LocalDate dateOfBirth;
    
    @Transient
    private Boolean isPrivate = false;
    
    @Transient
    private Boolean isVerified = false;
    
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
