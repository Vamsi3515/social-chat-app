package com.socialmedia.social.service;

import com.socialmedia.social.dto.UserProfileRequest;
import com.socialmedia.social.dto.UserProfileResponse;
import com.socialmedia.social.dto.UserSearchResult;
import com.socialmedia.social.entity.UserProfile;
import com.socialmedia.social.repository.FollowerRepository;
import com.socialmedia.social.repository.PostRepository;
import com.socialmedia.social.repository.UserProfileRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class UserProfileService {
    
    private final UserProfileRepository userProfileRepository;
    private final FollowerRepository followerRepository;
    private final PostRepository postRepository;
    private final BlockService blockService;
    
    @Transactional
    public UserProfileResponse createProfile(Long userId, String username, String email, String fullName) {
        if (userProfileRepository.existsByUserId(userId)) {
            throw new IllegalArgumentException("Profile already exists for this user");
        }
        
        UserProfile profile = new UserProfile();
        profile.setUserId(userId);
        profile.setUsername(username);
        profile.setEmail(email);
        profile.setFullName(fullName);
        profile.setIsPrivate(false);
        profile.setIsVerified(false);
        
        UserProfile savedProfile = userProfileRepository.save(profile);
        return mapToResponse(savedProfile, userId);
    }
    
    @Transactional(readOnly = true)
    public UserProfileResponse getProfile(Long userId, Long requestingUserId) {
        UserProfile profile = userProfileRepository.findByUserId(userId)
                .orElseThrow(() -> new RuntimeException("Profile not found"));
        
        return mapToResponseWithStats(profile, requestingUserId);
    }
    
    @Transactional(readOnly = true)
    public UserProfileResponse getProfileByUsername(String username, Long requestingUserId) {
        UserProfile profile = userProfileRepository.findByUsername(username)
                .orElseThrow(() -> new RuntimeException("Profile not found"));
        
        return mapToResponseWithStats(profile, requestingUserId);
    }
    
    @Transactional
    public UserProfileResponse updateProfile(Long userId, UserProfileRequest request) {
        UserProfile profile = userProfileRepository.findByUserId(userId)
                .orElseThrow(() -> new RuntimeException("Profile not found"));
        
        if (request.getFullName() != null) {
            profile.setFullName(request.getFullName());
        }
        if (request.getBio() != null) {
            profile.setBio(request.getBio());
        }
        if (request.getProfilePictureUrl() != null) {
            profile.setProfilePictureUrl(request.getProfilePictureUrl());
        }
        if (request.getCoverPhotoUrl() != null) {
            profile.setCoverPhotoUrl(request.getCoverPhotoUrl());
        }
        if (request.getLocation() != null) {
            profile.setLocation(request.getLocation());
        }
        if (request.getWebsite() != null) {
            profile.setWebsite(request.getWebsite());
        }
        if (request.getDateOfBirth() != null) {
            profile.setDateOfBirth(request.getDateOfBirth());
        }
        if (request.getIsPrivate() != null) {
            profile.setIsPrivate(request.getIsPrivate());
        }
        
        UserProfile updatedProfile = userProfileRepository.save(profile);
        return mapToResponseWithStats(updatedProfile, userId);
    }
    
    @Transactional(readOnly = true)
    public Page<UserSearchResult> searchUsers(String query, Long requestingUserId, Pageable pageable) {
        if (query == null || query.trim().isEmpty()) {
            throw new IllegalArgumentException("Search query cannot be empty");
        }
        
        List<Long> blockedUserIds = blockService.getBlockedUserIds(requestingUserId);
        List<Long> blockerUserIds = blockService.getBlockerUserIds(requestingUserId);
        
        Page<UserProfile> profiles = userProfileRepository.searchUsers(query.trim(), pageable);
        return profiles
            .filter(profile -> !blockedUserIds.contains(profile.getUserId()) && 
                              !blockerUserIds.contains(profile.getUserId()))
            .map(profile -> mapToSearchResult(profile, requestingUserId));
    }
    
    @Transactional(readOnly = true)
    public Page<UserSearchResult> searchPublicUsers(String query, Long requestingUserId, Pageable pageable) {
        if (query == null || query.trim().isEmpty()) {
            throw new IllegalArgumentException("Search query cannot be empty");
        }
        
        Page<UserProfile> profiles = userProfileRepository.searchPublicUsers(query.trim(), pageable);
        return profiles.map(profile -> mapToSearchResult(profile, requestingUserId));
    }
    
    @Transactional(readOnly = true)
    public Page<UserSearchResult> getSuggestedUsers(Long requestingUserId, Pageable pageable) {
        List<Long> followingIds = followerRepository.findFollowingIdsByUserId(requestingUserId);
        followingIds.add(requestingUserId);
        
        List<Long> blockedUserIds = blockService.getBlockedUserIds(requestingUserId);
        List<Long> blockerUserIds = blockService.getBlockerUserIds(requestingUserId);
        
        Page<UserProfile> profiles = userProfileRepository.searchPublicUsers("", pageable);
        
        return profiles
            .filter(profile -> !followingIds.contains(profile.getUserId()) &&
                              !blockedUserIds.contains(profile.getUserId()) &&
                              !blockerUserIds.contains(profile.getUserId()))
            .map(profile -> mapToSearchResult(profile, requestingUserId));
    }
    
    @Transactional(readOnly = true)
    public Page<UserSearchResult> getVerifiedUsers(Long requestingUserId, Pageable pageable) {
        Page<UserProfile> profiles = userProfileRepository.findByIsVerifiedTrue(pageable);
        return profiles.map(profile -> mapToSearchResult(profile, requestingUserId));
    }
    
    @Transactional(readOnly = true)
    public Page<UserSearchResult> searchByLocation(String location, Long requestingUserId, Pageable pageable) {
        Page<UserProfile> profiles = userProfileRepository.searchByLocation(location, pageable);
        return profiles.map(profile -> mapToSearchResult(profile, requestingUserId));
    }
    
    @Transactional(readOnly = true)
    public List<UserSearchResult> getUserProfilesByIds(List<Long> userIds, Long requestingUserId) {
        List<UserProfile> profiles = userProfileRepository.findByUserIdIn(userIds);
        return profiles.stream()
            .map(profile -> mapToSearchResult(profile, requestingUserId))
            .toList();
    }
    
    private UserProfileResponse mapToResponse(UserProfile profile, Long requestingUserId) {
        UserProfileResponse response = new UserProfileResponse();
        response.setUserId(profile.getUserId());
        response.setUsername(profile.getUsername());
        response.setFullName(profile.getFullName());
        response.setEmail(profile.getEmail());
        response.setBio(profile.getBio());
        response.setProfilePictureUrl(profile.getProfilePictureUrl());
        response.setCoverPhotoUrl(profile.getCoverPhotoUrl());
        response.setLocation(profile.getLocation());
        response.setWebsite(profile.getWebsite());
        response.setDateOfBirth(profile.getDateOfBirth());
        response.setIsPrivate(profile.getIsPrivate());
        response.setIsVerified(profile.getIsVerified());
        response.setCreatedAt(profile.getCreatedAt());
        response.setUpdatedAt(profile.getUpdatedAt());
        
        return response;
    }
    
    private UserProfileResponse mapToResponseWithStats(UserProfile profile, Long requestingUserId) {
        UserProfileResponse response = mapToResponse(profile, requestingUserId);
        
        response.setFollowersCount(followerRepository.countByFollowingId(profile.getUserId()));
        response.setFollowingCount(followerRepository.countByFollowerId(profile.getUserId()));
        response.setPostsCount(postRepository.countByUserId(profile.getUserId()));
        
        if (requestingUserId != null && !requestingUserId.equals(profile.getUserId())) {
            response.setIsFollowing(
                followerRepository.existsByFollowerIdAndFollowingId(requestingUserId, profile.getUserId())
            );
            response.setIsFollowedBy(
                followerRepository.existsByFollowerIdAndFollowingId(profile.getUserId(), requestingUserId)
            );
        } else {
            response.setIsFollowing(false);
            response.setIsFollowedBy(false);
        }
        
        return response;
    }
    
    private UserSearchResult mapToSearchResult(UserProfile profile, Long requestingUserId) {
        UserSearchResult result = new UserSearchResult();
        result.setUserId(profile.getUserId());
        result.setUsername(profile.getUsername());
        result.setFullName(profile.getFullName());
        result.setBio(profile.getBio());
        result.setProfilePictureUrl(profile.getProfilePictureUrl());
        result.setIsPrivate(profile.getIsPrivate());
        result.setIsVerified(profile.getIsVerified());
        
        result.setFollowersCount(followerRepository.countByFollowingId(profile.getUserId()));
        result.setFollowingCount(followerRepository.countByFollowerId(profile.getUserId()));
        
        if (requestingUserId != null && !requestingUserId.equals(profile.getUserId())) {
            result.setIsFollowing(
                followerRepository.existsByFollowerIdAndFollowingId(requestingUserId, profile.getUserId())
            );
        } else {
            result.setIsFollowing(false);
        }
        
        return result;
    }
}
