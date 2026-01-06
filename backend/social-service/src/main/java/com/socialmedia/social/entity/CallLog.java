package com.socialmedia.social.entity;

import jakarta.persistence.*;
import lombok.Data;

import java.time.Instant;

@Entity
@Table(name = "call_logs")
public class CallLog {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    private Long initiatorId;
    private Long callerId;
    private Long calleeId;
    private String type; // audio|video
    private String status; // initiated|accepted|rejected|ended|missed
    private String channel;
    private Long duration; // duration in seconds
    private String recordingUrl;
    private Instant createdAt = Instant.now();
    private Instant updatedAt = Instant.now();
    
    // Deletion flags - soft delete for specific users
    private Boolean deletedForCaller = false;
    private Boolean deletedForCallee = false;

    public CallLog() {}

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public Long getInitiatorId() { return initiatorId; }
    public void setInitiatorId(Long initiatorId) { this.initiatorId = initiatorId; }

    public Long getCallerId() { return callerId; }
    public void setCallerId(Long callerId) { this.callerId = callerId; }

    public Long getCalleeId() { return calleeId; }
    public void setCalleeId(Long calleeId) { this.calleeId = calleeId; }

    public String getType() { return type; }
    public void setType(String type) { this.type = type; }

    public String getStatus() { return status; }
    public void setStatus(String status) { 
        this.status = status; 
        this.updatedAt = Instant.now();
    }

    public String getChannel() { return channel; }
    public void setChannel(String channel) { this.channel = channel; }

    public Long getDuration() { return duration; }
    public void setDuration(Long duration) { 
        this.duration = duration;
        this.updatedAt = Instant.now();
    }

    public String getRecordingUrl() { return recordingUrl; }
    public void setRecordingUrl(String recordingUrl) { this.recordingUrl = recordingUrl; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }

    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }

    public Boolean getDeletedForCaller() { return deletedForCaller; }
    public void setDeletedForCaller(Boolean deletedForCaller) { this.deletedForCaller = deletedForCaller; }

    public Boolean getDeletedForCallee() { return deletedForCallee; }
    public void setDeletedForCallee(Boolean deletedForCallee) { this.deletedForCallee = deletedForCallee; }
}