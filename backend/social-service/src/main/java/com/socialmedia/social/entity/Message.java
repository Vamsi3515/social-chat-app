package com.socialmedia.social.entity;

import java.time.LocalDateTime;
import java.time.ZonedDateTime;
import java.time.ZoneId;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import jakarta.persistence.PrePersist;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

@Entity
@Table(name = "messages", indexes = {
    @Index(name = "idx_sender_receiver", columnList = "senderId,receiverId"),
    @Index(name = "idx_receiver_read", columnList = "receiverId,isRead")
})
@Data
@NoArgsConstructor
@AllArgsConstructor
public class Message {
    
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    
    @Column(nullable = false)
    private Long senderId;
    
    @Column(nullable = false)
    private Long receiverId;
    
    @Column(columnDefinition = "TEXT", nullable = false)
    private String content;
    
    @Column
    private String mediaUrl;
    
    @Column
    private String clientMessageId;
    
    @Column(nullable = false)
    private Boolean isRead = false;
    
    @Column
    private LocalDateTime readAt;
    
    @Column(nullable = false, updatable = false)
    private LocalDateTime createdAt;
    
    // ✅ NEW: Force UTC timezone on message creation
    @PrePersist
    protected void onCreate() {
        if (this.createdAt == null) {
            // Set createdAt to current UTC time
            this.createdAt = LocalDateTime.now(ZoneId.of("UTC"));
        }
    }
}
