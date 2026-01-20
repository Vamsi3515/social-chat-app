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
            System.out.println(TAG + " Calling MainActivity.invokeAcceptCall");
            MainActivity.invokeAcceptCall(callerId, channelName);
            System.out.println(TAG + " ✅ acceptCall invoked");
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
