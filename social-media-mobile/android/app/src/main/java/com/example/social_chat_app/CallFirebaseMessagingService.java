package com.example.social_chat_app;

import android.content.Intent;
import androidx.core.content.ContextCompat;
import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;

import android.content.Context;
import android.os.PowerManager;
import java.util.Map;

public class CallFirebaseMessagingService extends FirebaseMessagingService {
    private static final String TAG = "[CallFCMService]";

    @Override
    public void onMessageReceived(RemoteMessage remoteMessage) {
        super.onMessageReceived(remoteMessage);
        
        // ⚡ Acquire WakeLock immediately to keep CPU running
        PowerManager powerManager = (PowerManager) getSystemService(Context.POWER_SERVICE);
        PowerManager.WakeLock wakeLock = null;
        if (powerManager != null) {
            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "CallFCMService:WakeLock"
            );
            wakeLock.acquire(10000); // Hold for 10 seconds max
            System.out.println(TAG + " ⚡ WakeLock acquired for FCM processing");
        }

        try {
            Map<String, String> payload = remoteMessage.getData();
            if (payload == null || payload.isEmpty()) {
                System.out.println(TAG + " ⚠️ Received FCM message with no data");
                return;
            }
    
            String type = payload.get("type");
            if (type == null) {
                System.out.println(TAG + " ⚠️ Missing type field in data payload");
                return;
            }
    
            String typeUpper = type.toUpperCase();
            System.out.println(TAG + " ✅ Received call-related FCM data: " + typeUpper);
    
            switch (typeUpper) {
                case "CALL_INVITE":
                    startCallNotification(payload);
                    break;
                case "CALL_END":
                case "CALL_REJECT":
                    stopCallNotification();
                    break;
                default:
                    System.out.println(TAG + " ℹ️ Non-call data message ignored (type=" + type + ")");
            }
        } finally {
            if (wakeLock != null && wakeLock.isHeld()) {
                wakeLock.release();
                System.out.println(TAG + " ⚡ WakeLock released");
            }
        }
    }

    private void startCallNotification(Map<String, String> payload) {
        Intent intent = new Intent(this, CallNotificationService.class);
        intent.setAction("START_CALL");
        intent.putExtra("callerId", payload.get("callerId"));
        intent.putExtra("callerName", payload.get("callerName"));
        intent.putExtra("channelName", payload.get("channelName"));
        intent.putExtra("isVideo", Boolean.parseBoolean(payload.getOrDefault("isVideo", "false")));
        intent.putExtra("playRingtone", true);
        ContextCompat.startForegroundService(this, intent);
        System.out.println(TAG + " ✅ START_CALL requested via foreground service");
    }

    private void stopCallNotification() {
        Intent stopIntent = new Intent(this, CallNotificationService.class);
        stopIntent.setAction("STOP_CALL");
        ContextCompat.startForegroundService(this, stopIntent);
        System.out.println(TAG + " ✅ STOP_CALL requested");
    }
}
