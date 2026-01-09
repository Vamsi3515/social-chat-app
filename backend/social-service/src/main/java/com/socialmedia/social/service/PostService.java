package com.socialmedia.social.service;

import com.socialmedia.social.dto.PostRequest;
import com.socialmedia.social.dto.PostResponse;
import com.socialmedia.social.entity.Post;
import com.socialmedia.social.repository.*;
import com.socialmedia.social.entity.UserProfile;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class PostService {

    private final PostRepository postRepository;
    private final LikeRepository likeRepository;
    private final SaveRepository saveRepository;
    private final CommentRepository commentRepository;
    private final ShareRepository shareRepository;
    private final FollowerService followerService;
    private final BlockService blockService;
    private final UserProfileRepository userProfileRepository;

    @Value("${aws.s3.bucket-name:social-media-gidut-54513}")
    private String bucketName;

    @Value("${aws.s3.region:us-east-1}")
    private String region;

    @Transactional
    public PostResponse createPost(PostRequest request, Long userId) {
        Post post = new Post();
        post.setUserId(userId);
        // Handle null or empty content
        String content = request.getContent();
        post.setContent(content != null ? content.trim() : "");
        post.setImageUrls(request.getImageUrls() != null ? request.getImageUrls() : new ArrayList<>());
        post.setIsPublic(request.getIsPublic() != null ? request.getIsPublic() : Boolean.TRUE);
        
        Post savedPost = postRepository.saveAndFlush(post);
        return mapToResponse(savedPost, userId);
    }

    @Transactional
    public PostResponse updatePost(Long postId, PostRequest request, Long userId) {
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new RuntimeException("Post not found"));
        
        if (!post.getUserId().equals(userId)) {
            throw new RuntimeException("Unauthorized to update this post");
        }
        
        String content = request.getContent();
        post.setContent(content != null ? content.trim() : "");
        post.setImageUrls(request.getImageUrls() != null ? request.getImageUrls() : new ArrayList<>());
        post.setIsPublic(request.getIsPublic() != null ? request.getIsPublic() : post.getIsPublic());
        
        Post updatedPost = postRepository.save(post);
        return mapToResponse(updatedPost, userId);
    }

    @Transactional
    public void deletePost(Long postId, Long userId) {
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new RuntimeException("Post not found"));
        
        if (!post.getUserId().equals(userId)) {
            throw new RuntimeException("Unauthorized to delete this post");
        }
        
        commentRepository.deleteByPostId(postId);
        likeRepository.deleteByTargetTypeAndTargetId(com.socialmedia.social.entity.Like.LikeTargetType.POST, postId);
        saveRepository.deleteByPostId(postId);
        shareRepository.deleteByPostId(postId);
        
        postRepository.delete(post);
    }

    @Transactional(readOnly = true)
    public PostResponse getPost(Long postId, Long userId) {
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new RuntimeException("Post not found"));
        return mapToResponse(post, userId);
    }

    @Transactional(readOnly = true)
    public Page<PostResponse> getUserPosts(Long targetUserId, Long currentUserId, Pageable pageable) {
        // Fetch target user's profile to check privacy
        UserProfile targetProfile = userProfileRepository.findByUserId(targetUserId).orElse(null);
        boolean isPrivate = false;
        if (targetProfile != null && targetProfile.getIsPrivate() != null) {
            isPrivate = targetProfile.getIsPrivate();
        }

        // If private, only allow if current user is a follower or self
        if (isPrivate && !targetUserId.equals(currentUserId)) {
            boolean isFollowing = followerService.isFollowing(currentUserId, targetUserId);
            if (!isFollowing) {
                // Not allowed to view posts
                return Page.empty(pageable);
            }
        }

        Page<Post> posts = postRepository.findByUserIdOrderByCreatedAtDesc(targetUserId, pageable);
        return posts.map(post -> mapToResponse(post, currentUserId));
    }

    @Transactional(readOnly = true)
    public Page<PostResponse> getPublicPosts(Long userId, Pageable pageable) {
        Page<Post> posts = postRepository.findByIsPublicTrueOrderByCreatedAtDesc(pageable);
        return posts.map(post -> mapToResponse(post, userId));
    }

    @Transactional(readOnly = true)
    public Page<PostResponse> getFeed(Long userId, Pageable pageable) {
        List<Long> followingIds = followerService.getFollowingIds(userId);
        
        followingIds.add(userId);
        
        List<Long> blockedUserIds = blockService.getBlockedUserIds(userId);
        List<Long> blockerUserIds = blockService.getBlockerUserIds(userId);
        
        followingIds = followingIds.stream()
            .filter(id -> !blockedUserIds.contains(id) && !blockerUserIds.contains(id))
            .collect(Collectors.toList());
        
        if (followingIds.isEmpty()) {
            return Page.empty(pageable);
        }
        
        Page<Post> posts = postRepository.findByUserIdIn(followingIds, pageable);
        return posts.map(post -> mapToResponse(post, userId));
    }

    private PostResponse mapToResponse(Post post, Long userId) {
        PostResponse response = new PostResponse();
        response.setId(post.getId());
        response.setUserId(post.getUserId());
        response.setContent(post.getContent());
        
        // Convert S3 keys to full URLs (only if not already full URLs)
        List<String> fullImageUrls = post.getImageUrls().stream()
            .map(key -> {
                // If already a full URL, return as is
                if (key.startsWith("http://") || key.startsWith("https://")) {
                    return key;
                }
                // Otherwise construct the full URL
                return String.format("https://%s.s3.%s.amazonaws.com/%s", bucketName, region, key);
            })
            .collect(Collectors.toList());
        response.setImageUrls(fullImageUrls);
        
        response.setIsPublic(post.getIsPublic());
        response.setLikesCount(post.getLikesCount());
        response.setCommentsCount(post.getCommentsCount());
        response.setSharesCount(post.getSharesCount());
        response.setSavesCount(post.getSavesCount());
        response.setCreatedAt(post.getCreatedAt());
        response.setUpdatedAt(post.getUpdatedAt());

        userProfileRepository.findByUserId(post.getUserId()).ifPresent(profile -> {
            String name = profile.getFullName() != null && !profile.getFullName().isBlank()
                    ? profile.getFullName()
                    : profile.getUsername();
            response.setAuthorName(name);
            
            // Construct full S3 URL for profile picture
            String profilePictureUrl = profile.getProfilePictureUrl();
            System.out.println("[PROFILE PIC DEBUG] Original URL from DB: " + profilePictureUrl);
            System.out.println("[PROFILE PIC DEBUG] Bucket: " + bucketName + ", Region: " + region);
            if (profilePictureUrl != null && !profilePictureUrl.isEmpty()) {
                // Only construct URL if it's not already a full URL
                if (!profilePictureUrl.startsWith("http://") && !profilePictureUrl.startsWith("https://")) {
                    profilePictureUrl = String.format("https://%s.s3.%s.amazonaws.com/%s", 
                        bucketName, region, profilePictureUrl);
                    System.out.println("[PROFILE PIC DEBUG] Constructed URL: " + profilePictureUrl);
                } else {
                    System.out.println("[PROFILE PIC DEBUG] URL already complete: " + profilePictureUrl);
                }
            }
            response.setAuthorProfilePictureUrl(profilePictureUrl);
        });

        if (response.getAuthorName() == null || response.getAuthorName().isBlank()) {
            response.setAuthorName("User " + post.getUserId());
        }

        if (userId != null) {
            response.setIsLikedByCurrentUser(
                likeRepository.existsByUserIdAndTargetTypeAndTargetId(
                    userId, com.socialmedia.social.entity.Like.LikeTargetType.POST, post.getId()));
            response.setIsSavedByCurrentUser(
                saveRepository.existsByUserIdAndPostId(userId, post.getId()));
        }

        // --- Add sampleLikers logic ---
        // Get up to 10 most recent likers
        List<Long> likerIds = likeRepository.findRecentLikerUserIdsByPostIdAndTargetType(
            post.getId(), com.socialmedia.social.entity.Like.LikeTargetType.POST);
        List<Long> sampleIds = new ArrayList<>();
        if (userId != null && !likerIds.isEmpty()) {
            // Try to prioritize followings
            List<Long> followingIds = followerService.getFollowingIds(userId);
            // Add followings who liked first
            for (Long id : likerIds) {
                if (followingIds.contains(id) && !sampleIds.contains(id)) {
                    sampleIds.add(id);
                    if (sampleIds.size() >= 3) break;
                }
            }
            // If less than 3, fill with others
            if (sampleIds.size() < 3) {
                for (Long id : likerIds) {
                    if (!sampleIds.contains(id)) {
                        sampleIds.add(id);
                        if (sampleIds.size() >= 3) break;
                    }
                }
            }
        } else {
            // No user context, just take up to 3 likers
            for (Long id : likerIds) {
                sampleIds.add(id);
                if (sampleIds.size() >= 3) break;
            }
        }
        List<UserProfile> sampleLikers = sampleIds.isEmpty() ? new ArrayList<>() : userProfileRepository.findByUserIdIn(sampleIds);
        response.setSampleLikers(sampleLikers);
        // --- End sampleLikers logic ---

        return response;
    }
}
