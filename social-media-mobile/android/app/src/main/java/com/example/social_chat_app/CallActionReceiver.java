package com.example.social_chat_app;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * Handles Answer/Decline button actions from call notifications
 */
public class CallActionReceiver extends BroadcastReceiver {
    private static final String TAG = "[CallActionReceiver]";

    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        String channelName = intent.getStringExtra("channelName");
        String callerId = intent.getStringExtra("callerId");

        System.out.println(TAG + " onReceive: action=" + action + ", callerId=" + callerId);

        if ("ANSWER_CALL".equals(action)) {
            System.out.println(TAG + " 📞 ANSWER_CALL pressed");
            handleAnswerCall(context, channelName, callerId);
        } else if ("DECLINE_CALL".equals(action)) {
            System.out.println(TAG + " 📵 DECLINE_CALL pressed");
            handleDeclineCall(context, channelName, callerId);
        }

        // Stop the service
        stopCallNotificationService(context);
    }

    private void handleAnswerCall(Context context, String channelName, String callerId) {
        try {
            System.out.println(TAG + " 📞 Bringing app to foreground and answering call");
            
            // Launch MainActivity with AGGRESSIVE flags to bring to foreground
            Intent mainIntent = new Intent(context, MainActivity.class);
            mainIntent.setFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK | 
                Intent.FLAG_ACTIVITY_SINGLE_TOP | 
                Intent.FLAG_ACTIVITY_REORDER_TO_FRONT |  // Bring existing task to front
                Intent.FLAG_ACTIVITY_CLEAR_TOP           // Clear any activities above it
            );
            mainIntent.putExtra("callIncoming", true);
            mainIntent.putExtra("channelName", channelName);
            mainIntent.putExtra("callerId", callerId);
            mainIntent.putExtra("acceptCall", true); // Signal to automatically accept
            context.startActivity(mainIntent);
            System.out.println(TAG + " ✅ startActivity called to bring app to foreground");
            
            // Increase delay to ensure app UI is fully visible and ready
            try {
                Thread.sleep(500); // Increased from 300ms to 500ms for better visibility
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
            
            // Now invoke the Flutter method to handle the call acceptance
            // This will trigger the Flutter acceptCall handler
            MainActivity.invokeAcceptCall(callerId, channelName);
            System.out.println(TAG + " ✅ Answer action completed - acceptCall invoked");
        } catch (Exception e) {
            System.out.println(TAG + " ❌ Error handling answer call: " + e.getMessage());
            e.printStackTrace();
        }
    }

    private void handleDeclineCall(Context context, String channelName, String callerId) {
        try {
            System.out.println(TAG + " Calling MainActivity.invokeDeclineCall");
            MainActivity.invokeDeclineCall(callerId, channelName);
            System.out.println(TAG + " ✅ declineCall invoked");
        } catch (Exception e) {
            System.out.println(TAG + " ❌ Error handling decline call: " + e.getMessage());
            e.printStackTrace();
        }
    }

    private void stopCallNotificationService(Context context) {
        try {
            Intent stopIntent = new Intent(context, CallNotificationService.class);
            stopIntent.setAction("STOP_CALL");
            context.stopService(stopIntent);
            System.out.println(TAG + " ✅ Service stop intent sent");
        } catch (Exception e) {
            System.out.println(TAG + " ❌ Error stopping service: " + e.getMessage());
        }
    }
}
