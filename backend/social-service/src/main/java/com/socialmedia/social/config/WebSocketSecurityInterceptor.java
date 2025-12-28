package com.socialmedia.social.config;

import com.socialmedia.social.security.JwtTokenProvider;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.stereotype.Component;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import java.util.Collections;
import java.util.List;

@Component
@RequiredArgsConstructor
@Slf4j
public class WebSocketSecurityInterceptor implements ChannelInterceptor {

    private final JwtTokenProvider jwtTokenProvider;

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);

        if (accessor == null) {
            return message;
        }

        if (StompCommand.CONNECT.equals(accessor.getCommand())) {
            try {
                // Read the Authorization header from the STOMP CONNECT frame
                List<String> authHeaders = accessor.getNativeHeader("Authorization");
                String token = null;

                if (authHeaders != null && !authHeaders.isEmpty()) {
                    String authHeader = authHeaders.get(0);
                    if (authHeader.startsWith("Bearer ")) {
                        token = authHeader.substring(7);
                    }
                }

                if (token != null && jwtTokenProvider.validateToken(token)) {
                    Long userId = jwtTokenProvider.getUserIdFromToken(token);
                    if (userId != null) {
                        // Store userId in session attributes
                        accessor.getSessionAttributes().put("userId", userId);

                        // Set a Principal so convertAndSendToUser routes reliably
                        UsernamePasswordAuthenticationToken principal =
                                new UsernamePasswordAuthenticationToken(userId.toString(), null, Collections.emptyList());
                        accessor.setUser(principal);

                        log.info("[WS] CONNECT userId={} principal set", userId);
                    } else {
                        log.warn("[WS] Token valid but userId not found");
                    }
                } else {
                    log.warn("[WS] No/invalid token found in connection headers");
                }
            } catch (Exception e) {
                log.error("[WS] Error processing CONNECT", e);
            }
        }

        return message;
    }
}
