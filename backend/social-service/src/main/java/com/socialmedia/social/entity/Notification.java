package com.socialmedia.social.entity;

import jakarta.persistence.*;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

@Entity
@Table(name = "notifications",
    indexes = {@Index(name = "idx_recipient_id", columnList = "recipient_id")}
)
@Data
@NoArgsConstructor
@AllArgsConstructor
public class Notification {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "recipient_id", nullable = false)
    private Long recipientId;

    @Column(name = "type", nullable = false)
    private String type; // e.g., LIKE, COMMENT, FOLLOW

    @Column(name = "actor_id")
    private Long actorId; // user who caused the notification

    @Column(name = "target_id")
    private Long targetId; // e.g., postId or commentId

    @Column(name = "body", length = 1024)
    private String body;

    @Column(name = "is_read")
    private Boolean isRead = false;

    @CreationTimestamp
    @Column(name = "created_at", nullable = false, updatable = false)
    private LocalDateTime createdAt;
}
