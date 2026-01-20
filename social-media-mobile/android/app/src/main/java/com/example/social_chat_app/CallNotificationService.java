package com.example.social_chat_app;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.IBinder;

import androidx.core.app.NotificationCompat;
import androidx.core.content.ContextCompat;

/**
 * Foreground Service for WhatsApp-style incoming call notifications
 * Keeps call active even if app is backgrounded with persistent ringtone
 */
public class CallNotificationService extends Service {
    private static final String CHANNEL_ID = "call_channel";
    private static final int NOTIFICATION_ID = 9999;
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
                stopForeground(true);
                stopSelf();
            }
        }

        // Keep service running even if process is killed
        return START_STICKY;
    }

    private void startForegroundNotification(String callerName) {
        System.out.println(TAG + " startForegroundNotification: callerName=" + callerName);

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
            
            // Set call ringtone (not notification sound)
            Uri ringtoneUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE);
            channel.setSound(ringtoneUri, new android.media.AudioAttributes.Builder()
                    .setUsage(android.media.AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .build());

            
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

        // Create main intent to open app when notification tapped
        Intent mainIntent = new Intent(this, MainActivity.class);
        mainIntent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
        mainIntent.putExtra("callIncoming", true);
        mainIntent.putExtra("channelName", channelName);
        mainIntent.putExtra("callerId", callerId);
        PendingIntent mainPendingIntent = PendingIntent.getActivity(
                this,
                0,
                mainIntent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );

        // Build the ongoing notification with call ringtone
        Uri ringtoneUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE);
        System.out.println(TAG + " 🔊 Ringtone URI: " + ringtoneUri);
        
        NotificationCompat.Builder builder = new NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle(isVideo ? "📹 Incoming Video Call" : "☎️ Incoming Call")
                .setContentText("From " + callerName)
                .setContentIntent(mainPendingIntent)
                .setSound(ringtoneUri, android.media.AudioAttributes.USAGE_VOICE_COMMUNICATION) // ✅ Use call ringtone with voice usage
                .setAutoCancel(false)
                .setOngoing(true) // ✅ KEY: Can't swipe away, persistent
                .setCategory(NotificationCompat.CATEGORY_CALL) // ✅ KEY: System treats as call
                .setPriority(NotificationCompat.PRIORITY_MAX) // ✅ KEY: Max priority
                .setFullScreenIntent(mainPendingIntent, true) // ✅ KEY: Shows on lock screen
                .addAction(android.R.drawable.ic_menu_call, "Answer", answerPendingIntent)
                .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Decline", declinePendingIntent)
                .setVibrate(new long[]{0, 500, 500, 500}) // ✅ Vibration pattern for incoming call
                .setColor(ContextCompat.getColor(this, android.R.color.holo_green_dark))
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC); // ✅ Show on lock screen

        Notification notification = builder.build();

        // Start foreground service with notification
        System.out.println(TAG + " 📢 Starting foreground service with notification");
        System.out.println(TAG + " DEBUG: Notification ID: " + NOTIFICATION_ID);
        System.out.println(TAG + " DEBUG: Channel ID: " + CHANNEL_ID);
        System.out.println(TAG + " DEBUG: Title: " + (isVideo ? "📹 Incoming Video Call" : "☎️ Incoming Call"));
        
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIFICATION_ID, notification, android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL);
                System.out.println(TAG + " ✅ startForeground called (Android 14+)");
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                startForeground(NOTIFICATION_ID, notification, android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL);
                System.out.println(TAG + " ✅ startForeground called (Android 13)");
            } else {
                startForeground(NOTIFICATION_ID, notification);
                System.out.println(TAG + " ✅ startForeground called (Android 12 and below)");
            }
            
            // Also notify notification manager to ensure it's displayed
            NotificationManager notificationManager = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
            if (notificationManager != null) {
                notificationManager.notify(NOTIFICATION_ID, notification);
                System.out.println(TAG + " ✅ notificationManager.notify() also called");
            }
            
            System.out.println(TAG + " ✅ Foreground service started successfully");
        } catch (Exception e) {
            System.out.println(TAG + " ❌ Error starting foreground: " + e.getMessage());
            e.printStackTrace();
        }
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onDestroy() {
        System.out.println(TAG + " onDestroy called - stopping foreground");
        stopForeground(true);
        super.onDestroy();
    }
}
