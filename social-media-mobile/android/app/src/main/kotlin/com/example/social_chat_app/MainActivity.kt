package com.example.social_chat_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.social_chat_app/call"
    private val TAG = "[MainActivity]"

    companion object {
        @JvmStatic
        var methodChannel: MethodChannel? = null

        @JvmStatic
        fun invokeAcceptCall(callerId: String, channelName: String) {
            println("[MainActivity] 📞 invokeAcceptCall: callerId=$callerId, channel=$channelName")
            methodChannel?.invokeMethod("acceptCall", mapOf(
                "callerId" to callerId,
                "channelName" to channelName
            ))
        }

        @JvmStatic
        fun invokeDeclineCall(callerId: String, channelName: String) {
            println("[MainActivity] 📵 invokeDeclineCall: callerId=$callerId, channel=$channelName")
            methodChannel?.invokeMethod("declineCall", mapOf(
                "callerId" to callerId,
                "channelName" to channelName
            ))
        }
    }

    override fun onResume() {
        super.onResume()
        println("$TAG ✅ onResume called - App is now in foreground")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        println("$TAG 📞 onNewIntent called - App brought to foreground")
        setIntent(intent)
        
        // If this is an answer call intent, handle it
        if (intent.getBooleanExtra("acceptCall", false)) {
            val callerId = intent.getStringExtra("callerId")
            val channelName = intent.getStringExtra("channelName")
            println("$TAG 📞 onNewIntent: Handling accept call for $callerId")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Setup MethodChannel for call notifications
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "startCallNotification" -> {
                            val callerId = call.argument<String>("callerId")
                            val callerName = call.argument<String>("callerName")
                            val channelName = call.argument<String>("channelName")
                            val isVideo = call.argument<Boolean>("isVideo")

                            println("$TAG startCallNotification: $callerName (video=$isVideo)")

                            startCallNotification(
                                callerId ?: "0",
                                callerName ?: "Incoming Call",
                                channelName ?: "",
                                isVideo ?: false
                            )
                            result.success(null)
                        }

                        "stopCallNotification" -> {
                            println("$TAG stopCallNotification")
                            stopCallNotification()
                            result.success(null)
                        }

                        "showBackgroundCallNotification" -> {
                            val callerName = call.argument<String>("callerName")
                            val channelName = call.argument<String>("channelName")
                            println("$TAG showBackgroundCallNotification: $callerName")
                            showBackgroundCallNotification(
                                callerName ?: "Call in Progress",
                                channelName ?: ""
                            )
                            result.success(null)
                        }

                        "hideBackgroundCallNotification" -> {
                            println("$TAG hideBackgroundCallNotification")
                            hideBackgroundCallNotification()
                            result.success(null)
                        }

                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    println("$TAG ❌ Error in method call: ${e.message}")
                    e.printStackTrace()
                    result.error("ERROR", e.message, null)
                }
            }
    }

    private fun startCallNotification(
        callerId: String,
        callerName: String,
        channelName: String,
        isVideo: Boolean
    ) {
        println("$TAG 📞 startCallNotification called")

        val intent = Intent(this, CallNotificationService::class.java).apply {
            action = "START_CALL"
            putExtra("callerId", callerId)
            putExtra("callerName", callerName)
            putExtra("channelName", channelName)
            putExtra("isVideo", isVideo)
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                try {
                    startForegroundService(intent)
                    println("$TAG ✅ startForegroundService succeeded")
                } catch (e: Exception) {
                    // If startForegroundService fails (app backgrounded), fall back to regular service
                    println("$TAG ⚠️ startForegroundService failed (${e.message}), falling back to startService")
                    startService(intent)
                }
            } else {
                startService(intent)
            }
            println("$TAG ✅ startCallNotification sent to service")
        } catch (e: Exception) {
            println("$TAG ❌ Error starting service: ${e.message}")
            e.printStackTrace()
        }
    }

    private fun stopCallNotification() {
        println("$TAG 📵 stopCallNotification called")

        val intent = Intent(this, CallNotificationService::class.java).apply {
            action = "STOP_CALL"
        }

        try {
            stopService(intent)
            println("$TAG ✅ stopCallNotification sent to service")
        } catch (e: Exception) {
            println("$TAG ❌ Error stopping service: ${e.message}")
            e.printStackTrace()
        }
    }

    fun handleAnswerCall(channelName: String, callerId: String) {
        println("$TAG 📞 handleAnswerCall: callerId=$callerId, channel=$channelName")
        try {
            methodChannel?.invokeMethod("acceptCall", mapOf(
                "callerId" to callerId,
                "channelName" to channelName
            ))
            println("$TAG ✅ acceptCall sent to Flutter")
        } catch (e: Exception) {
            println("$TAG ❌ Error calling acceptCall: ${e.message}")
            e.printStackTrace()
        }
    }

    fun handleDeclineCall(channelName: String, callerId: String) {
        println("$TAG 📵 handleDeclineCall: callerId=$callerId, channel=$channelName")
        try {
            methodChannel?.invokeMethod("declineCall", mapOf(
                "callerId" to callerId,
                "channelName" to channelName
            ))
            println("$TAG ✅ declineCall sent to Flutter")
        } catch (e: Exception) {
            println("$TAG ❌ Error calling declineCall: ${e.message}")
            e.printStackTrace()
        }
    }

    private fun showBackgroundCallNotification(callerName: String, channelName: String) {
        println("$TAG 📱 showBackgroundCallNotification: $callerName")
        
        // 🔴 BUG FIX #2: Use service method to show background notification
        try {
            val intent = Intent(this, CallNotificationService::class.java).apply {
                action = "SHOW_BACKGROUND_NOTIFICATION"
                putExtra("callerName", callerName)
                putExtra("channelName", channelName)
            }
            startService(intent)
            println("$TAG ✅ Background notification service called")
        } catch (e: Exception) {
            println("$TAG ❌ Error showing background notification: ${e.message}")
        }
    }
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("callIncoming", true)
            putExtra("channelName", channelName)
        }
        val pendingIntent = PendingIntent.getActivity(
            this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        // Build notification
        val notification = NotificationCompat.Builder(this, "background_call_channel")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("📱 Background Call Running")
            .setContentText("From $callerName - Tap to return")
            .setContentIntent(pendingIntent)
            .setAutoCancel(false)
            .setOngoing(true) // Persistent - can't swipe away
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setVibrate(LongArray(0)) // No vibration for background notification
            .build()
        
        notificationManager.notify(10001, notification)
        println("$TAG ✅ Background call notification shown")
    }

    private fun hideBackgroundCallNotification() {
        println("$TAG 📵 hideBackgroundCallNotification")
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.cancel(10001)
        println("$TAG ✅ Background call notification hidden")
    }
}
