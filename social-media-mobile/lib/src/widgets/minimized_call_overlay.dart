import 'package:flutter/material.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import '../models/user_profile.dart';
import '../services/user_profile_cache.dart';
import '../services/call_signaling_service.dart';
import '../state/call_state_manager.dart';
import '../navigation/root_navigator_key.dart';
import '../screens/call_screen.dart';

/// Builds the minimized call overlay widgets to be added to a Stack
List<Widget> buildMinimizedCallOverlay({
  required BuildContext context,
  required Map<String, dynamic> callPayload,
  required bool isVideo,
}) {
  final callState = CallStateManager().currentState;
  
  // Get user profile synchronously from cache
  final toUserId = callPayload['toUserId'] as int? ?? 
                   callPayload['fromUserId'] as int? ?? 
                   0;
  final cachedProfile = UserProfileCache().getCachedOnly(toUserId);
  final userName = cachedProfile?.fullName ?? 'User';
  
  String stateLabel = '';
  switch (callState) {
    case CallState.outgoingCalling:
      stateLabel = 'Calling...';
      break;
    case CallState.incomingRinging:
      stateLabel = 'Ringing...';
      break;
    case CallState.inCall:
      stateLabel = 'In call';
      break;
    default:
      stateLabel = 'Call';
  }
  
  void maximizeCall() {
    print('[MinimizedCallOverlay] 📱 Maximizing call - CallOverlayManager will handle screen');
    // Just un-minimize - CallOverlayManager will automatically show the correct screen
    // based on current call state (CallingLoaderScreen, IncomingCallScreen, or CallScreen)
    CallStateManager().setMinimized(false);
  }
  
  Future<void> endCall() async {
    print('[MinimizedCallOverlay] 🔴 Ending call from minimized overlay');
    
    try {
      final fromUserId = callPayload['fromUserId'] as int? ?? 0;
      final toUserId = callPayload['toUserId'] as int? ?? 0;
      final channelName = callPayload['channelName'] as String? ?? '';

      CallSignalingService().sendCallEnd(
        fromUserId: fromUserId,
        toUserId: toUserId,
        channelName: channelName,
      );
    } catch (e) {
      print('[MinimizedCallOverlay] ⚠️ Failed to send end signal: $e');
    }

    CallStateManager().reset();
  }
  
  final List<Widget> widgets = [];
  
  // For audio calls: Show green bar at top
  if (!isVideo) {
    widgets.add(
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Material(
          color: Colors.green[700],
          child: SafeArea(
            bottom: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  // Tap to expand
                  Expanded(
                    child: GestureDetector(
                      onTap: maximizeCall,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.phone,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  userName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  stateLabel,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Maximize button
                  GestureDetector(
                    onTap: maximizeCall,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white24,
                      ),
                      child: const Icon(
                        Icons.call,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // End Call Button
                  GestureDetector(
                    onTap: endCall,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.red,
                      ),
                      child: const Icon(
                        Icons.call_end,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
  
  // For video calls: Show floating draggable video preview (ALL states)
  if (isVideo) {
    final agoraEngine = CallStateManager().agoraService?.engine;
    final isConnected = callState == CallState.inCall;
    
    widgets.add(
      Positioned(
        right: 20, // Fixed position at top-right
        top: 100,
        child: GestureDetector(
          onTap: () {
            print('[MinimizedCallOverlay] 📱 Video preview tapped - maximizing');
            maximizeCall();
          },
          child: Container(
            width: 120,
            height: 160,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.5),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Stack(
              children: [
                // Background - gradient like calling screen (when not connected)
                if (!isConnected)
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFFB8E6D5),
                          const Color(0xFFA8D8C8),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                
                // Video feed (only when connected and engine available)
                if (isConnected && agoraEngine != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AgoraVideoView(
                      controller: VideoViewController.remote(
                        rtcEngine: agoraEngine,
                        canvas: VideoCanvas(uid: toUserId),
                        connection: RtcConnection(
                          channelId: callPayload['channelName'] as String? ?? '',
                        ),
                      ),
                    ),
                  ),
                
                // Receiver's profile picture (when not connected - calling/ringing)
                if (!isConnected)
                  Center(
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 8,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: cachedProfile?.profilePictureUrl != null
                            ? Image.network(
                                cachedProfile!.profilePictureUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  // Fallback to first letter if image fails
                                  return Container(
                                    color: Colors.grey[300],
                                    child: Center(
                                      child: Text(
                                        userName.isNotEmpty ? userName[0].toUpperCase() : '?',
                                        style: TextStyle(
                                          color: Colors.grey[700],
                                          fontSize: 32,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              )
                            : Container(
                                color: Colors.grey[300],
                                child: Center(
                                  child: Text(
                                    userName.isNotEmpty ? userName[0].toUpperCase() : '?',
                                    style: TextStyle(
                                      color: Colors.grey[700],
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                
                // User name overlay at bottom
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(0.7),
                          Colors.transparent,
                        ],
                      ),
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(10),
                        bottomRight: Radius.circular(10),
                      ),
                    ),
                    child: Text(
                      userName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                
                // End call button at top-right of preview
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: endCall,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.red,
                      ),
                      child: const Icon(
                        Icons.call_end,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  
  return widgets;
}
