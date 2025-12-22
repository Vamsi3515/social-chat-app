package com.socialmedia.social.service;

import io.agora.rtc.RtcTokenBuilder;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class AgoraTokenService {

    @Value("${agora.app-id:}")
    private String appId;

    @Value("${agora.app-cert:}")
    private String appCert;

    public String getAppId() {
        return appId;
    }

    /**
     * Build an Agora RTC token using RtcTokenBuilder.
     * This creates a token for a uid (int) with an expiration (in seconds).
     */
    public String buildRtcToken(String channelName, int uid) {
        if (appId == null || appId.isEmpty() || appCert == null || appCert.isEmpty()) {
            return "";
        }

        int expireInSeconds = 60 * 60; // 1 hour
        int currentTs = (int) (System.currentTimeMillis() / 1000);
        int privilegeExpiredTs = currentTs + expireInSeconds;

        RtcTokenBuilder tokenBuilder = new RtcTokenBuilder();
        return tokenBuilder.buildTokenWithUid(appId, appCert, channelName, uid, RtcTokenBuilder.Role.Role_Publisher, privilegeExpiredTs);
    }
}
