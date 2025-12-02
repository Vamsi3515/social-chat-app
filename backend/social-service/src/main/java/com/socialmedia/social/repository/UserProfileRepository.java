package com.socialmedia.social.repository;

import com.socialmedia.social.entity.UserProfile;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface UserProfileRepository extends JpaRepository<UserProfile, Long> {
    
    Optional<UserProfile> findByUserId(Long userId);
    
    Optional<UserProfile> findByUsername(String username);
    
    Optional<UserProfile> findByEmail(String email);
    
    boolean existsByUserId(Long userId);
    
    boolean existsByUsername(String username);
    
    boolean existsByEmail(String email);
    
    @Query("SELECT u FROM UserProfile u WHERE " +
           "LOWER(u.username) LIKE LOWER(CONCAT('%', :query, '%')) OR " +
           "LOWER(u.fullName) LIKE LOWER(CONCAT('%', :query, '%'))")
    Page<UserProfile> searchUsers(@Param("query") String query, Pageable pageable);
    
    @Query("SELECT u FROM UserProfile u WHERE " +
           "u.isPrivate = false AND (" +
           "LOWER(u.username) LIKE LOWER(CONCAT('%', :query, '%')) OR " +
           "LOWER(u.fullName) LIKE LOWER(CONCAT('%', :query, '%')))")
    Page<UserProfile> searchPublicUsers(@Param("query") String query, Pageable pageable);
    
    List<UserProfile> findByUserIdIn(List<Long> userIds);
    
    Page<UserProfile> findByIsVerifiedTrue(Pageable pageable);
    
    @Query("SELECT u FROM UserProfile u WHERE " +
           "LOWER(u.location) LIKE LOWER(CONCAT('%', :location, '%'))")
    Page<UserProfile> searchByLocation(@Param("location") String location, Pageable pageable);
}
