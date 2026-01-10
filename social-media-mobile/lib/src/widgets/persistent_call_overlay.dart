import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import '../state/call_state_manager.dart';
import '../screens/call_screen.dart';
import '../screens/calls/calling_loader_screen.dart';
import '../screens/calls/incoming_call_screen.dart';
import '../models/user_profile.dart';
import '../services/api_service.dart';
import '../services/call_signaling_service.dart';
import '../services/user_profile_cache.dart';
import '../services/call_notification_service.dart';

/// Persistent call overlay widget that displays at app level
/// Shows calls as overlays instead of blocking full-screen navigation
/// Allows minimization and background app usage like WhatsApp
class PersistentCallOverlay extends StatefulWidget {
  final Widget child;

  const PersistentCallOverlay({
    super.key,
    required this.child,
  });

  @override
  State<PersistentCallOverlay> createState() => _PersistentCallOverlayState();
}

class _PersistentCallOverlayState extends State<PersistentCallOverlay> {
  bool _isMinimized = false;
  UserProfile? _remoteUserProfile;
  int? _myUserId;
  Offset _videoWindowPosition = const Offset(20, 100); // For draggable video window
  int _remoteUid = 0; // Track remote user UID for video

  @override
  void initState() {
    super.initState();
    _loadUserId();
  }

  Future<void> _loadUserId() async {
    final userId = await ApiService.getUserId();
    if (mounted) {
      setState(() {
        _myUserId = userId;
      });
    }
  }

  Future<void> _loadRemoteUserProfile(int userId) async {
    if (userId <= 0) return;
    try {
      // 🔥 FIRST: Try to get from cache (instant display)
      final cachedProfile = UserProfileCache().getCachedOnly(userId);
      if (cachedProfile != null && mounted) {
        print('[PersistentCallOverlay] ✅ Using CACHED profile for userId=$userId: ${cachedProfile.fullName}');
        setState(() {
          _remoteUserProfile = cachedProfile;
        });
        // Don't return - also fetch fresh in background
      }
      
      // 🔄 THEN: Fetch from cache (which fetches from API if needed)
      print('[PersistentCallOverlay] 🔄 Fetching fresh profile for userId=$userId');
      final profile = await UserProfileCache().getProfile(userId);
      if (profile != null && mounted) {
        setState(() {
          _remoteUserProfile = profile;
        });
      }
    } catch (e) {
      print('[PersistentCallOverlay] ❌ Failed to load remote user profile: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CallStateManager>(
      builder: (context, callStateManager, _) {
        final callState = callStateManager.currentState;
        final payload = callStateManager.activeCallPayload;

        // When call state changes, load remote user profile
        if (callState != CallState.idle && payload != null) {
          final remoteUserId =
              payload['toUserId'] as int? ?? payload['fromUserId'] as int? ?? 0;
          if (remoteUserId > 0 && _remoteUserProfile == null) {
            _loadRemoteUserProfile(remoteUserId);
          }
          
          // Subscribe to remote UID updates for video calls
          final isVideo = payload['isVideo'] as bool? ?? false;
          if (isVideo && callState == CallState.inCall) {
            callStateManager.agoraService?.onRemoteUid.listen((uid) {
              if (mounted) {
                setState(() {
                  _remoteUid = uid;
                });
              }
            });
          }
        }

        // No call overlay if idle
        if (callState == CallState.idle) {
          _isMinimized = false;
          _remoteUserProfile = null;
          _remoteUid = 0;
          return widget.child;
        }

        // If minimized, show appropriate minimized view
        if (_isMinimized) {
          final isVideo = payload?['isVideo'] as bool? ?? false;
          final channelName = payload?['channelName'] as String? ?? '';
          final remoteUserId = payload?['toUserId'] as int? ?? payload?['fromUserId'] as int? ?? 0;
          
          // Show notification when minimized
          Future.microtask(() async {
            await CallNotificationService().showMinimizedCallNotification(
              userName: _remoteUserProfile?.fullName ?? 'User $remoteUserId',
              isVideo: isVideo,
              callId: channelName,
            );
          });
          
          // Video calls: show floating video preview
          if (isVideo) {
            return Stack(
              children: [
                widget.child,
                _buildFloatingVideoPreview(context, callStateManager),
              ],
            );
          }
          
          // Audio calls: show text bar at top
          return Stack(
            children: [
              widget.child,
              _buildMinimizedCallBar(context, callStateManager),
            ],
          );
        }

        // Otherwise show full call screen overlay
        if (callState != CallState.idle) {
          final channelName = payload?['channelName'] as String? ?? '';
          
          // Cancel notification when expanded
          CallNotificationService().cancelCallNotification(channelName);
          
          return Stack(
            children: [
              widget.child,
              _buildFullCallOverlay(context, callStateManager),
            ],
          );
        }

        return widget.child;
      },
    );
  }

  Widget _buildMinimizedCallBar(
    BuildContext context,
    CallStateManager callStateManager,
  ) {
    final payload = callStateManager.activeCallPayload;
    final remoteUserId =
        payload?['toUserId'] as int? ?? payload?['fromUserId'] as int? ?? 0;
    final userName = _remoteUserProfile?.fullName ?? 'User $remoteUserId';
    final callState = callStateManager.currentState;
    final isVideo = payload?['isVideo'] as bool? ?? false;
    final channelName = payload?['channelName'] as String? ?? '';
    final fromUserId = payload?['fromUserId'] as int? ?? _myUserId ?? 0;
    final toUserId = payload?['toUserId'] as int? ?? remoteUserId;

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

    return Positioned(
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
                    onTap: () {
                      setState(() {
                        _isMinimized = false;
                      });
                    },
                    child: Row(
                      children: [
                        Icon(
                          isVideo ? Icons.videocam : Icons.phone,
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
                  onTap: () {
                    setState(() {
                      _isMinimized = false;
                    });
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white24,
                    ),
                    child: const Icon(Icons.call,
                        color: Colors.white, size: 20),
                  ),
                ),
                const SizedBox(width: 8),
                // End Call Button - Large and Red
                GestureDetector(
                  onTap: () async {
                    // Full cleanup similar to CallScreen._endCall()
                    try {
                      final signalingService = CallSignalingService();

                      // Send call end signal to other user
                      signalingService.sendCallEnd(
                        fromUserId: fromUserId,
                        toUserId: toUserId,
                        channelName: channelName,
                      );

                      // Update call status in backend with duration
                      await signalingService.updateCallEnded(
                        fromUserId: fromUserId,
                        toUserId: toUserId,
                        channelName: channelName,
                        isVideo: isVideo,
                        durationSeconds: 0, // Duration will be logged properly
                      );
                    } catch (e) {
                      print('Error ending call: $e');
                    }

                    // Finally reset state to idle
                    callStateManager.reset();
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red[600],
                    ),
                    child: const Icon(Icons.call_end,
                        color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingVideoPreview(
    BuildContext context,
    CallStateManager callStateManager,
  ) {
    final payload = callStateManager.activeCallPayload;
    final agoraService = callStateManager.agoraService;
    final channelName = payload?['channelName'] as String? ?? '';

    return Positioned(
      left: _videoWindowPosition.dx,
      top: _videoWindowPosition.dy,
      child: GestureDetector(
        onPanUpdate: (details) {
          // Allow dragging the video window
          setState(() {
            _videoWindowPosition = Offset(
              (_videoWindowPosition.dx + details.delta.dx).clamp(0.0, 300),
              (_videoWindowPosition.dy + details.delta.dy).clamp(0.0, 600),
            );
          });
        },
        child: GestureDetector(
          onTap: () {
            // Expand to full screen
            setState(() {
              _isMinimized = false;
            });
          },
          child: Container(
            width: 140,
            height: 200,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 8,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                children: [
                  // Remote video feed from Agora
                  if (agoraService?.engine != null && _remoteUid != 0)
                    AgoraVideoView(
                      controller: VideoViewController.remote(
                        rtcEngine: agoraService!.engine!,
                        canvas: VideoCanvas(uid: _remoteUid),
                        connection: RtcConnection(channelId: channelName),
                      ),
                    )
                  else
                    Container(
                      color: Colors.grey[800],
                      child: const Center(
                        child: Icon(Icons.videocam_off, 
                          color: Colors.white54, 
                          size: 40
                        ),
                      ),
                    ),
                  // Expand button overlay
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.green[600],
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(8),
                      child: const Icon(
                        Icons.fullscreen,
                        color: Colors.white,
                        size: 16,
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

  Widget _buildFullCallOverlay(
    BuildContext context,
    CallStateManager callStateManager,
  ) {
    final callState = callStateManager.currentState;
    final payload = callStateManager.activeCallPayload;

    // Determine remote user ID
    final remoteUserId =
        payload?['toUserId'] as int? ?? payload?['fromUserId'] as int? ?? 0;

    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            // Semi-transparent background
            GestureDetector(
              onTap: () {
                // Tapping background minimizes call
                setState(() {
                  _isMinimized = true;
                });
              },
              child: Container(
                color: Colors.black26,
              ),
            ),
            // Call screen content
            Align(
              alignment: Alignment.center,
              child: _buildCallScreenForState(
                context,
                callState,
                payload,
                remoteUserId,
                callStateManager,
              ),
            ),
            // Minimize button (top left)
            Positioned(
              top: 16,
              left: 16,
              child: SafeArea(
                child: FloatingActionButton.small(
                  backgroundColor: Colors.white.withOpacity(0.9),
                  onPressed: () {
                    setState(() {
                      _isMinimized = true;
                    });
                  },
                  child: const Icon(Icons.unfold_less, color: Colors.black87, size: 24),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCallScreenForState(
    BuildContext context,
    CallState callState,
    Map<String, dynamic>? payload,
    int remoteUserId,
    CallStateManager callStateManager,
  ) {
    switch (callState) {
      case CallState.outgoingCalling:
        return CallingLoaderScreen(payload: payload ?? {});

      case CallState.incomingRinging:
        return IncomingCallScreen(
          payload: payload ?? {},
        );

      case CallState.inCall:
        final channelName = payload?['channelName'] as String? ?? '';
        final isVideo = payload?['isVideo'] as bool? ?? false;
        return CallScreen(
          otherUserId: remoteUserId,
          channelName: channelName,
          isVideo: isVideo,
        );

      default:
        return const SizedBox.shrink();
    }
  }
}
