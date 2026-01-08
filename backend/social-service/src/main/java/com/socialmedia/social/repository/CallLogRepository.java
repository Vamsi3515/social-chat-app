package com.socialmedia.social.repository;

import com.socialmedia.social.entity.CallLog;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface CallLogRepository extends JpaRepository<CallLog, Long> {
	// Fetch call logs where user is initiator or receiver, most recent first, excluding soft-deleted
	@Query("SELECT c FROM CallLog c WHERE " +
	       "((c.initiatorId = :userId AND c.deletedForInitiator = false) OR " +
	       "(c.receiverId = :userId AND c.deletedForReceiver = false)) " +
	       "ORDER BY c.createdAt DESC")
	List<CallLog> findCallLogsForUser(@Param("userId") Long userId);
}