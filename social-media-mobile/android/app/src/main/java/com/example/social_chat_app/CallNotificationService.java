package com.example.social_chat_app;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;
import android.view.WindowManager;

import androidx.core.app.NotificationCompat;
import androidx.core.content.ContextCompat;

/**
 * Foreground Service for WhatsApp-style incoming call notifications
 * Keeps call active even if app is backgrounded with persistent ringtone
 */
public class CallNotificationService extends Service {
    private static final String CHANNEL_ID = "call_channel";
    private static final String BACKGROUND_CHANNEL_ID = "background_call_channel";
    private static final int NOTIFICATION_ID = 9999;
    private PowerManager.WakeLock wakeLock;
    private static final int BACKGROUND_NOTIFICATION_ID = 10001;
    private static final String TAG = "[CallNotificationService]";

    private String callerId = "Unknown";
    private String channelName = "";
    private boolean isVideo = false;

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null) {
            String action = intent.getAction();
            System.out.println(TAG + " onStartCommand: action=" + action);

            if ("START_CALL".equals(action)) {
                // Extract call details from intent
                callerId = intent.getStringExtra("callerId");
                String callerName = intent.getStringExtra("callerName");
                channelName = intent.getStringExtra("channelName");
                isVideo = intent.getBooleanExtra("isVideo", false);

                System.out.println(TAG + " START_CALL: callerId=" + callerId + ", name=" + callerName + ", video=" + isVideo);

                // Start foreground with ongoing notification and ringtone
                startForegroundNotification(callerName);

            } else if ("STOP_CALL".equals(action)) {
                System.out.println(TAG + " STOP_CALL received - stopping service");
                removeBackgroundCallNotification();  // 🔴 BUG FIX #2: Remove background notification when call ends
                stopForeground(true);
                stopSelf();
            } else if ("SHOW_BACKGROUND_NOTIFICATION".equals(action)) {
                // 🔴 BUG FIX #2: Show background "Call Running" notification
                String callerName = intent.getStringExtra("callerName");
                channelName = intent.getStringExtra("channelName");
                System.out.println(TAG + " SHOW_BACKGROUND_NOTIFICATION: " + callerName);
                showBackgroundCallNotification(callerName);
            } else if ("HIDE_BACKGROUND_NOTIFICATION".equals(action)) {
                // 🔴 BUG FIX #2: Hide background notification
                System.out.println(TAG + " HIDE_BACKGROUND_NOTIFICATION");
                removeBackgroundCallNotification();
            }
        }

        // Keep service running even if process is killed
        return START_STICKY;
    }

    private void startForegroundNotification(String callerName) {
        System.out.println(TAG + " startForegroundNotification: callerName=" + callerName);

        // 🔴 FIX #3: Acquire wake lock to wake screen even when phone is sleeping
        try {
            PowerManager powerManager = (PowerManager) getSystemService(Context.POWER_SERVICE);
            if (wakeLock == null && powerManager != null) {
                wakeLock = powerManager.newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK | 
                    PowerManager.ACQUIRE_CAUSES_WAKEUP |
                    PowerManager.ON_AFTER_RELEASE,
                    "CallNotification:WakeLock"
                );
                wakeLock.acquire(60000); // 60 seconds
                System.out.println(TAG + " ✅ Wake lock acquired - screen will wake up");
            }
        } catch (Exception e) {
            System.out.println(TAG + " ⚠️ Wake lock error: " + e.getMessage());
        }

        // Create notification channel for Android 8+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(
                    CHANNEL_ID,
                    "Call Notifications",
                    NotificationManager.IMPORTANCE_MAX
            );
            channel.setDescription("Incoming call notifications");
            channel.enableVibration(true);
            channel.setShowBadge(true);
            channel.setBypassDnd(true); // Allow interruption even in Do Not Disturb mode
            channel.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC); // Show on lock screen
            
            // 🔴 FIX #4: Set call ringtone with proper audio stream (STREAM_RING for calls)
            Uri ringtoneUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE);
            AudioAttributes audioAttributes = new AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)  // Ringtone usage
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)  // Sonification type
                    .setLegacyStreamType(AudioManager.STREAM_RING)  // Ring stream (important!)
                    .build();
            channel.setSound(ringtoneUri, audioAttributes);

            
            NotificationManager notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (notificationManager != null) {
                notificationManager.createNotificationChannel(channel);
                System.out.println(TAG + " ✅ Notification channel created: " + CHANNEL_ID);
            }
        }

        // Create answer intent for notification action
        Intent answerIntent = new Intent(this, CallActionReceiver.class);
        answerIntent.setAction("ANSWER_CALL");
        answerIntent.putExtra("channelName", channelName);
        answerIntent.putExtra("callerId", callerId);
        PendingIntent answerPendingIntent = PendingIntent.getBroadcast(
                this,
                1,
                answerIntent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );

        // Create decline intent for notification action
        Intent declineIntent = new Intent(this, CallActionReceiver.class);
        declineIntent.setAction("DECLINE_CALL");
        declineIntent.putExtra("channelName", channelName);
        declineIntent.putExtra("callerId", callerId);
        PendingIntent declinePendingIntent = PendingIntent.getBroadcast(
                this,
                2,
                declineIntent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );

        // 🔴 FIX #3: Build notification with lock screen and wake flags
        NotificationCompat.Builder builder = new NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle("📞 " + callerName)
                .setContentText("Incoming Call")
                .setOngoing(true)  // Make non-dismissible
                .setPriority(NotificationCompat.PRIORITY_MAX)  // Max priority
                .setCategory(NotificationCompat.CATEGORY_CALL)  // Mark as call
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)  // Show on lock screen
                .setFullScreenIntent(createFullScreenIntent(), true)  // Wake screen and show fullscreen
                .setAutoCancel(false)  // Don't auto dismiss
                .setOnlyAlertOnce(false);  // Keep alerting (ring continuously)
        
        // Add Answer action button (green)
        builder.addAction(
                android.R.drawable.ic_menu_call,
                "Answer",
                answerPendingIntent
        );
        
        // 🔴 BUG FIX #1: Add Decline action button (red)
        builder.addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Decline",
                declinePendingIntent
        );

        // Vibration pattern
        long[] vibratePattern = {0, 500, 500, 500};
        builder.setVibrate(vibratePattern);

        try {
            // Try to start as foreground service
            startForeground(NOTIFICATION_ID, builder.build());
            System.out.println(TAG + " ✅ Started as foreground service");
        } catch (Exception e) {
            // If can't start foreground, just post notification and let system handle it
            System.out.println(TAG + " ⚠️ Can't start foreground (app backgrounded), posting notification only: " + e.getMessage());
            NotificationManager notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (notificationManager != null) {
                notificationManager.notify(NOTIFICATION_ID, builder.build());
                System.out.println(TAG + " ✅ Notification posted directly");
            }
        }

        // Redundant notify call to ensure notification appears
        try {
            NotificationManager notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (notificationManager != null) {
                notificationManager.notify(NOTIFICATION_ID, builder.build());
                System.out.println(TAG + " ✅ Notification confirmed posted");
            }
        } catch (Exception e) {
            System.out.println(TAG + " ❌ Error posting notification: " + e.getMessage());
        }
    }

    /// 🔴 BUG FIX #2: Show background "Call Running" notification
    public void showBackgroundCallNotification(String callerName) {
        System.out.println(TAG + " 📱 showBackgroundCallNotification called for: " + callerName);
        
        // Create notification channel for Android 8+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(
                    BACKGROUND_CHANNEL_ID,
                    "Active Calls",
                    NotificationManager.IMPORTANCE_HIGH
            );
            channel.setDescription("Active call in progress");
            channel.enableVibration(false); // Don't vibrate for background notification
            channel.setShowBadge(true);
            
            NotificationManager notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (notificationManager != null) {
                notificationManager.createNotificationChannel(channel);
                System.out.println(TAG + " ✅ Background notification channel created");
            }
        }

        // Create intent to open app and return to call screen when tapped
        Intent callIntent = new Intent(this, MainActivity.class);
        callIntent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        callIntent.putExtra("callIncoming", true);
        callIntent.putExtra("channelName", channelName);
        callIntent.putExtra("callerId", callerId);
        PendingIntent callPendingIntent = PendingIntent.getActivity(
                this,
                100,
                callIntent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );

        // Build background "Call in Progress" notification
        NotificationCompat.Builder bgBuilder = new NotificationCompat.Builder(this, BACKGROUND_CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle("📱 Call in Progress")
                .setContentText("Tap to return to call")
                .setContentIntent(callPendingIntent)
                .setAutoCancel(false)
                .setOngoing(true)  // Persistent, can't swipe away
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_CALL);

        try {
            NotificationManager notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (notificationManager != null) {
                notificationManager.notify(BACKGROUND_NOTIFICATION_ID, bgBuilder.build());
                System.out.println(TAG + " ✅ Background call notification posted");
            }
        } catch (Exception e) {
            System.out.println(TAG + " ❌ Error posting background notification: " + e.getMessage());
        }
    }

    /// 🔴 BUG FIX #2: Remove background "Call Running" notification
    public void removeBackgroundCallNotification() {
        System.out.println(TAG + " 📵 removeBackgroundCallNotification called");
        try {
            NotificationManager notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (notificationManager != null) {
                notificationManager.cancel(BACKGROUND_NOTIFICATION_ID);
                System.out.println(TAG + " ✅ Background notification removed");
            }
        } catch (Exception e) {
            System.out.println(TAG + " ❌ Error removing background notification: " + e.getMessage());
        }
    }

    private PendingIntent createFullScreenIntent() {
        Intent mainIntent = new Intent(this, MainActivity.class);
        mainIntent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
        mainIntent.putExtra("callIncoming", true);
        mainIntent.putExtra("channelName", channelName);
        mainIntent.putExtra("callerId", callerId);
        return PendingIntent.getActivity(
                this,
                0,
                mainIntent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onDestroy() {
        System.out.println(TAG + " onDestroy called - stopping foreground");
        
        // Release wake lock
        if (wakeLock != null && wakeLock.isHeld()) {
            wakeLock.release();
            System.out.println(TAG + " ✅ Wake lock released");
        }
        
        stopForeground(true);
        super.onDestroy();
    }
}
