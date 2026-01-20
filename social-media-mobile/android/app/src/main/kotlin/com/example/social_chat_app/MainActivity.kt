package com.example.social_chat_app

import android.content.Intent
import android.os.Build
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
                startForegroundService(intent)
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
}
