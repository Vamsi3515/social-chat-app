package com.socialmedia.social.service;

import com.socialmedia.social.entity.Comment;
import com.socialmedia.social.entity.Like;
import com.socialmedia.social.entity.Like.LikeTargetType;
import com.socialmedia.social.entity.Post;
import com.socialmedia.social.repository.CommentRepository;
import com.socialmedia.social.repository.LikeRepository;
import com.socialmedia.social.repository.PostRepository;
import com.socialmedia.social.service.NotificationService;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@RequiredArgsConstructor
public class LikeService {

    private final LikeRepository likeRepository;
    private final PostRepository postRepository;
    private final CommentRepository commentRepository;
    private final NotificationService notificationService;

    @Transactional
    public void likePost(Long postId, Long userId) {
        if (likeRepository.existsByUserIdAndTargetTypeAndTargetId(userId, LikeTargetType.POST, postId)) {
            throw new RuntimeException("Post already liked");
        }
        
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new RuntimeException("Post not found"));
        
        Like like = new Like();
        like.setUserId(userId);
        like.setTargetType(LikeTargetType.POST);
        like.setTargetId(postId);
        
        likeRepository.save(like);
        
        // Use atomic increment to prevent race condition
        postRepository.incrementLikesCount(postId);

        // notify post author
        if (!post.getUserId().equals(userId)) {
            String body = "liked your post";
            notificationService.createNotification(post.getUserId(), "LIKE", userId, postId, body);
        }
    }

    @Transactional
    public void unlikePost(Long postId, Long userId) {
        Like like = likeRepository.findByUserIdAndTargetTypeAndTargetId(userId, LikeTargetType.POST, postId)
                .orElseThrow(() -> new RuntimeException("Like not found"));
        
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new RuntimeException("Post not found"));
        
        likeRepository.delete(like);
        
        // Use atomic decrement to prevent race condition
        postRepository.decrementLikesCount(postId);
    }

    @Transactional
    public void likeComment(Long commentId, Long userId) {
        if (likeRepository.existsByUserIdAndTargetTypeAndTargetId(userId, LikeTargetType.COMMENT, commentId)) {
            throw new RuntimeException("Comment already liked");
        }
        
        Comment comment = commentRepository.findById(commentId)
                .orElseThrow(() -> new RuntimeException("Comment not found"));
        
        Like like = new Like();
        like.setUserId(userId);
        like.setTargetType(LikeTargetType.COMMENT);
        like.setTargetId(commentId);
        
        likeRepository.save(like);
        
        // Use atomic increment to prevent race condition
        commentRepository.incrementLikesCount(commentId);

        // notify comment author (only for comment likes)
        if (!comment.getUserId().equals(userId)) {
            String body = "liked your comment";
            notificationService.createNotification(comment.getUserId(), "LIKE", userId, commentId, body);
        }
    }

    @Transactional
    public void unlikeComment(Long commentId, Long userId) {
        Like like = likeRepository.findByUserIdAndTargetTypeAndTargetId(userId, LikeTargetType.COMMENT, commentId)
                .orElseThrow(() -> new RuntimeException("Like not found"));
        
        Comment comment = commentRepository.findById(commentId)
                .orElseThrow(() -> new RuntimeException("Comment not found"));
        
        likeRepository.delete(like);
        
        // Use atomic decrement to prevent race condition
        commentRepository.decrementLikesCount(commentId);
    }
}
