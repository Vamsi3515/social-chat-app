import 'package:flutter/material.dart';
import '../../state/call_state_manager.dart';
import '../../services/call_signaling_service.dart';
import '../../services/api_service.dart';
import '../../services/user_profile_cache.dart';
import '../../services/call_api.dart';
import '../../services/chat_websocket_service.dart';
import '../../models/call_history.dart';
import '../../models/user_profile.dart';

class CallingLoaderScreen extends StatefulWidget {
  final Map<String, dynamic> payload;
  const CallingLoaderScreen({super.key, required this.payload});

  @override
  State<CallingLoaderScreen> createState() => _CallingLoaderScreenState();
}

class _CallingLoaderScreenState extends State<CallingLoaderScreen> {
  UserProfile? _otherUserProfile;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    try {
      final toUserId = widget.payload['toUserId'] as int? ?? 0;
      
      // 🔥 FIRST: Try to get from cache (instant display)
      final cachedProfile = UserProfileCache().getCachedOnly(toUserId);
      if (cachedProfile != null && mounted) {
        print('[CallingLoaderScreen] ✅ Using CACHED profile for userId=$toUserId: ${cachedProfile.fullName}');
        setState(() {
          _otherUserProfile = cachedProfile;
        });
        // Don't return - also fetch fresh in background
      }
      
      // 🔄 THEN: Fetch from cache (which fetches from API if needed)
      print('[CallingLoaderScreen] 🔄 Fetching fresh profile for userId=$toUserId');
      final profile = await UserProfileCache().getProfile(toUserId);
      if (profile != null && mounted) {
        setState(() {
          _otherUserProfile = profile;
        });
      }
    } catch (e) {
      print('[CallingLoaderScreen] ❌ Failed to load user profile: $e');
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[parts.length - 1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final channel = widget.payload['channelName'] as String? ?? '';
    final isVideo = widget.payload['isVideo'] as bool? ?? true;
    final fromUserId = widget.payload['fromUserId'] as int? ?? 0;
    final toUserId = widget.payload['toUserId'] as int? ?? 0;
    
    final userName = _otherUserProfile?.fullName ?? 'User $toUserId';
    final userInitials = _getInitials(userName);

    return WillPopScope(
      onWillPop: () async {
        // Handle back button - minimize call instead of ending
        print('[CallingLoaderScreen] 📱 Back pressed - minimizing call');
        CallStateManager().setMinimized(true);
        Navigator.of(context).pop();
        return false;
      },
      child: Scaffold(
        body: Stack(
          children: [
            Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    theme.colorScheme.primary.withOpacity(0.1),
                    theme.scaffoldBackgroundColor,
                    theme.scaffoldBackgroundColor,
                  ],
                ),
              ),
              child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(flex: 2),
              
              // User avatar (static, no animation)
              Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: _otherUserProfile?.profilePictureUrl != null
                    ? CircleAvatar(
                        radius: 70,
                        backgroundImage: NetworkImage(_otherUserProfile!.profilePictureUrl!),
                      )
                    : CircleAvatar(
                        radius: 70,
                        backgroundColor: theme.colorScheme.primary,
                        child: Text(
                          userInitials,
                          style: const TextStyle(fontSize: 48, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
              ),
              
              const SizedBox(height: 40),
              
              // User name
              Text(
                userName,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onBackground,
                ),
              ),
              
              const SizedBox(height: 12),
              
              // Calling status badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isVideo ? 'Calling (video)...' : 'Calling (audio)...',
                      style: TextStyle(
                        fontSize: 14,
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              
              const Spacer(flex: 3),
              
              // End call button
              Padding(
                padding: const EdgeInsets.only(bottom: 60),
                child: GestureDetector(
                  onTap: () async {
                    final channel = widget.payload['channelName'] as String? ?? '';
                    final fromUserId = widget.payload['fromUserId'] as int? ?? 0;
                    final toUserId = widget.payload['toUserId'] as int? ?? 0;
                    
                    print('[CallingLoaderScreen] 🔴 ============ END BUTTON PRESSED (calling state) ============');
                    print('[CallingLoaderScreen] ❌ End button pressed - cancelling call');
                    
                    try {
                      print('[CallingLoaderScreen] 🔴 Sending CALL_REJECT signal...');
                      // Send CALL_REJECT to notify receiver
                      CallSignalingService().sendCallReject(
                        fromUserId: fromUserId,
                        toUserId: toUserId,
                        channelName: channel,
                      );
                    } catch (e) {
                      print('[CallingLoaderScreen] ⚠️ Failed to send reject signal: $e');
                    }
                    
                    try {
                      // Update the call record in the database with "rejected" status
                      print('[CallingLoaderScreen] 📝 Fetching calls to find call ID for channel: $channel');
                      final calls = await CallApi.fetchCallHistory();
                      
                      // Find the call matching this channel (should be the most recent one with this channel)
                      CallHistory? targetCall;
                      for (final call in calls) {
                        if (call.status == CallStatus.initiated) {
                          targetCall = call;
                          break;
                        }
                      }
                      
                      if (targetCall != null) {
                        print('[CallingLoaderScreen] ✅ Found call ID: ${targetCall.id} for channel: $channel');
                        final success = await CallApi.updateCallStatus(targetCall.id, 'rejected', duration: 0);
                        if (success) {
                          print('[CallingLoaderScreen] ✅ Call status updated to rejected');
                          
                          // Notify all listeners that call history changed - use WebSocket to notify CallsScreenV2
                          print('[CallingLoaderScreen] 📡 Broadcasting CALL_HISTORY_UPDATED notification');
                          try {
                            ChatWebSocketService().sendCallSignal('CALL_HISTORY_UPDATED', {
                              'type': 'CALL_STATUS_CHANGED',
                              'callId': targetCall.id,
                              'status': 'rejected',
                            });
                          } catch (e) {
                            print('[CallingLoaderScreen] ⚠️ Failed to broadcast: $e');
                          }
                        } else {
                          print('[CallingLoaderScreen] ❌ Failed to update call status');
                        }
                      } else {
                        print('[CallingLoaderScreen] ⚠️ Call not found in history for channel: $channel');
                      }
                    } catch (e) {
                      print('[CallingLoaderScreen] ⚠️ Error updating call status: $e');
                    }
                    
                    try {
                      print('[CallingLoaderScreen] 🔴 Calling CallStateManager().reset()...');
                      // Reset call state to IDLE
                      CallStateManager().reset();
                    } catch (e) {
                      print('[CallingLoaderScreen] ⚠️ Failed to reset call state: $e');
                    }
                    print('[CallingLoaderScreen] 🔴 ============ END BUTTON COMPLETE (calling state) ============');
                    
                    // Pop back to previous screen
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withOpacity(0.4),
                          blurRadius: 15,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.call_end,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
            ),
            // Minimize button at top left
            Positioned(
              top: 16,
              left: 16,
              child: SafeArea(
                child: GestureDetector(
                  onTap: () {
                    print('[CallingLoaderScreen] 📱 Minimize button pressed');
                    CallStateManager().setMinimized(true);
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.keyboard_arrow_down,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
