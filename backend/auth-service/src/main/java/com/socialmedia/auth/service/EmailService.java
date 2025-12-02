package com.socialmedia.auth.service;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;

@Service
@RequiredArgsConstructor
@Slf4j
public class EmailService {
    
    private final JavaMailSender mailSender;
    
    @Value("${spring.mail.username}")
    private String fromEmail;
    
    @Value("${app.frontend.url:http://localhost:3000}")
    private String frontendUrl;
    
    @Async
    public void sendPasswordResetEmail(String toEmail, String username, String resetToken) {
        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(fromEmail);
            message.setTo(toEmail);
            message.setSubject("Password Reset Request - Social Media App");
            
            String resetLink = frontendUrl + "/reset-password?token=" + resetToken;
            
            message.setText(String.format("""
                Hi %s,
                
                We received a request to reset your password for your Social Media account.
                
                Click the link below to reset your password:
                %s
                
                This link will expire in 1 hour.
                
                If you didn't request a password reset, please ignore this email or contact support if you have concerns.
                
                Best regards,
                Social Media Team
                """, username, resetLink));
            
            mailSender.send(message);
            log.info("Password reset email sent to: {}", toEmail);
            
        } catch (Exception e) {
            log.error("Failed to send password reset email to: {}", toEmail, e);
        }
    }
    
    @Async
    public void sendWelcomeEmail(String toEmail, String username) {
        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(fromEmail);
            message.setTo(toEmail);
            message.setSubject("Welcome to Social Media App!");
            
            message.setText(String.format("""
                Hi %s,
                
                Welcome to Social Media App! 🎉
                
                Your account has been successfully created. You can now:
                • Create and share posts
                • Follow other users
                • Like, comment, and interact with content
                • Customize your profile
                • And much more!
                
                Get started by visiting: %s
                
                If you have any questions, feel free to reach out to our support team.
                
                Happy posting!
                Social Media Team
                """, username, frontendUrl));
            
            mailSender.send(message);
            log.info("Welcome email sent to: {}", toEmail);
            
        } catch (Exception e) {
            log.error("Failed to send welcome email to: {}", toEmail, e);
        }
    }
    
    @Async
    public void sendPasswordChangedEmail(String toEmail, String username) {
        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(fromEmail);
            message.setTo(toEmail);
            message.setSubject("Password Changed - Social Media App");
            
            message.setText(String.format("""
                Hi %s,
                
                Your password has been successfully changed.
                
                If you made this change, you can safely ignore this email.
                
                If you didn't change your password, please contact our support team immediately at support@socialmedia.com
                
                Best regards,
                Social Media Team
                """, username));
            
            mailSender.send(message);
            log.info("Password changed notification sent to: {}", toEmail);
            
        } catch (Exception e) {
            log.error("Failed to send password changed email to: {}", toEmail, e);
        }
    }
    
    @Async
    public void sendNewFollowerNotification(String toEmail, String username, String followerUsername) {
        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(fromEmail);
            message.setTo(toEmail);
            message.setSubject("New Follower - Social Media App");
            
            message.setText(String.format("""
                Hi %s,
                
                %s started following you!
                
                Check out their profile: %s/profile/%s
                
                Best regards,
                Social Media Team
                """, username, followerUsername, frontendUrl, followerUsername));
            
            mailSender.send(message);
            log.info("New follower notification sent to: {}", toEmail);
            
        } catch (Exception e) {
            log.error("Failed to send follower notification to: {}", toEmail, e);
        }
    }
    
    @Async
    public void sendPostLikedNotification(String toEmail, String username, String likerUsername) {
        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(fromEmail);
            message.setTo(toEmail);
            message.setSubject("Someone Liked Your Post - Social Media App");
            
            message.setText(String.format("""
                Hi %s,
                
                %s liked your post!
                
                Check your notifications: %s/notifications
                
                Best regards,
                Social Media Team
                """, username, likerUsername, frontendUrl));
            
            mailSender.send(message);
            log.info("Post liked notification sent to: {}", toEmail);
            
        } catch (Exception e) {
            log.error("Failed to send post liked notification to: {}", toEmail, e);
        }
    }
    
    @Async
    public void sendNewCommentNotification(String toEmail, String username, String commenterUsername, String commentText) {
        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(fromEmail);
            message.setTo(toEmail);
            message.setSubject("New Comment on Your Post - Social Media App");
            
            String truncatedComment = commentText.length() > 100 
                ? commentText.substring(0, 100) + "..." 
                : commentText;
            
            message.setText(String.format("""
                Hi %s,
                
                %s commented on your post:
                "%s"
                
                View the full comment: %s/notifications
                
                Best regards,
                Social Media Team
                """, username, commenterUsername, truncatedComment, frontendUrl));
            
            mailSender.send(message);
            log.info("New comment notification sent to: {}", toEmail);
            
        } catch (Exception e) {
            log.error("Failed to send comment notification to: {}", toEmail, e);
        }
    }
}
