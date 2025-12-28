package com.socialmedia.social.scheduler;

import com.socialmedia.social.entity.UserProfile;
import com.socialmedia.social.repository.UserProfileRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.LocalDateTime;
import java.util.List;

@Component
@RequiredArgsConstructor
@Slf4j
public class PresenceCleanupScheduler {

    private final UserProfileRepository userProfileRepository;

    /**
     * Every 30s, mark users offline if they haven't sent a heartbeat in the last 45s.
     * This recovers cases where websocket disconnect events are missed (app killed, network drop).
     */
    @Scheduled(fixedDelay = 30000)
    public void markStaleUsersOffline() {
        LocalDateTime cutoff = LocalDateTime.now().minusSeconds(45);
        List<UserProfile> stale = userProfileRepository.findStaleOnlineUsers(cutoff);
        if (stale.isEmpty()) {
            return;
        }
        for (UserProfile profile : stale) {
            profile.setIsOnline(false);
        }
        userProfileRepository.saveAll(stale);
        log.info("[Presence] Marked {} stale users offline (cutoff={})", stale.size(), cutoff);
    }
}
