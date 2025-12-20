package com.socialmedia.social.repository;

import com.socialmedia.social.entity.FollowRequest;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface FollowRequestRepository extends JpaRepository<FollowRequest, Long> {
    boolean existsByRequesterIdAndTargetId(Long requesterId, Long targetId);
    Page<FollowRequest> findByTargetIdOrderByCreatedAtDesc(Long targetId, Pageable pageable);
    Optional<FollowRequest> findByRequesterIdAndTargetId(Long requesterId, Long targetId);
}
