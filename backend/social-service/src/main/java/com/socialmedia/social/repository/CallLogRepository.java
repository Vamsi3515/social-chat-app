package com.socialmedia.social.repository;

import com.socialmedia.social.entity.CallLog;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface CallLogRepository extends JpaRepository<CallLog, Long> {
	// Fetch call logs where user is caller or callee, most recent first
	@Query("SELECT c FROM CallLog c WHERE c.callerId = :userId OR c.calleeId = :userId ORDER BY c.createdAt DESC")
	List<CallLog> findCallLogsForUser(@Param("userId") Long userId);
	
	// Find the most recent call log by channel (to update status)
	Optional<CallLog> findFirstByChannelOrderByCreatedAtDesc(String channel);
