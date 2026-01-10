import 'package:flutter/material.dart';
import '../../services/call_signaling_service.dart';
import '../../state/call_state_manager.dart';
import '../../screens/call_screen.dart';
import '../../services/api_service.dart';
import '../../services/user_profile_cache.dart';
import '../../services/call_api.dart';
import '../../services/chat_websocket_service.dart';
import '../../models/call_history.dart';
import '../../models/user_profile.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

class IncomingCallScreen extends StatefulWidget {
  final Map<String, dynamic> payload;

  const IncomingCallScreen({super.key, required this.payload});

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> with SingleTickerProviderStateMixin {
  int _myUserId = 0;
  late AnimationController _rippleController;
  UserProfile? _callerProfile;

  @override
  void initState() {
    super.initState();
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    
    // play ringtone
    FlutterRingtonePlayer().playRingtone(looping: true, volume: 1.0);
    ApiService.getUserId().then((id) {
      setState(() => _myUserId = id ?? 0);
    }).catchError((_) {});
    
    _loadCallerProfile();
  }

  Future<void> _loadCallerProfile() async {
    try {
      final fromUserId = widget.payload['fromUserId'] as int? ?? 0;
      
      // 🔥 FIRST: Try to get from cache (instant display)
      final cachedProfile = UserProfileCache().getCachedOnly(fromUserId);
      if (cachedProfile != null && mounted) {
        print('[IncomingCallScreen] ✅ Using CACHED profile for caller userId=$fromUserId: ${cachedProfile.fullName}');
        setState(() {
          _callerProfile = cachedProfile;
        });
        // Don't return - also fetch fresh in background
      }
      
      // 🔄 THEN: Fetch from cache (which fetches from API if needed)
      print('[IncomingCallScreen] 🔄 Fetching fresh profile for caller userId=$fromUserId');
      final profile = await UserProfileCache().getProfile(fromUserId);
      if (profile != null && mounted) {
        setState(() {
          _callerProfile = profile;
        });
      }
    } catch (e) {
      print('[IncomingCallScreen] ❌ Failed to load caller profile: $e');
    }
  }

  @override
  void dispose() {
    _rippleController.dispose();
    FlutterRingtonePlayer().stop();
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
    final payload = widget.payload;
    final fromUserId = payload['fromUserId'] as int? ?? 0;
    final channel = payload['channelName'] as String? ?? '';
    final isVideo = payload['isVideo'] as bool? ?? true;
    
    final callerName = _callerProfile?.fullName ?? 'User $fromUserId';
    final callerInitials = _getInitials(callerName);

    return Scaffold(
      body: Container(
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
            children: [
              const Spacer(flex: 2),
              
              // Ripple animation around avatar
              Stack(
                alignment: Alignment.center,
                children: [
                  // Animated ripples
                  AnimatedBuilder(
                    animation: _rippleController,
                    builder: (context, child) {
                      return Container(
                        width: 200 + (_rippleController.value * 50),
                        height: 200 + (_rippleController.value * 50),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.primary.withOpacity(0.3 - (_rippleController.value * 0.3)),
                            width: 2,
                          ),
                        ),
                      );
                    },
                  ),
                  
                  // Caller avatar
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
                    child: _callerProfile?.profilePictureUrl != null
                        ? CircleAvatar(
                            radius: 70,
                            backgroundImage: NetworkImage(_callerProfile!.profilePictureUrl!),
                          )
                        : CircleAvatar(
                            radius: 70,
                            backgroundColor: theme.colorScheme.primary,
                            child: Text(
                              callerInitials,
                              style: const TextStyle(fontSize: 48, color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                  ),
                ],
              ),
              
              const SizedBox(height: 40),
              
              // Caller name
              Text(
                callerName,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onBackground,
                ),
              ),
              
              const SizedBox(height: 12),
              
              // Incoming call badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Incoming ${isVideo ? 'video' : 'audio'} call...',
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              
              const Spacer(flex: 3),
              
              // Action buttons
              Padding(
                padding: const EdgeInsets.only(bottom: 60),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Decline button
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () async {
                            FlutterRingtonePlayer().stop();
                            final myId = _myUserId != 0
                                ? _myUserId
                                : await ApiService.getUserId();
                            
                            print('[IncomingCallScreen] ❌ Reject button pressed - rejecting call');
                            
                            // Send CALL_REJECT signal
                            CallSignalingService().sendCallReject(
                                fromUserId: myId ?? 0,
                                toUserId: fromUserId,
                                channelName: channel);
                            
                            // Update the call status in database
                            try {
                              print('[IncomingCallScreen] 📝 Fetching calls to find call ID for channel: $channel');
                              final calls = await CallApi.fetchCallHistory();
                              
                              // Find the incoming call matching this channel (should have status "initiated" from caller)
                              CallHistory? targetCall;
                              for (final call in calls) {
                                if (call.status == CallStatus.initiated) {
                                  targetCall = call;
                                  break;
                                }
                              }
                              
                              if (targetCall != null) {
                                print('[IncomingCallScreen] ✅ Found call ID: ${targetCall.id} for channel: $channel');
                                final success = await CallApi.updateCallStatus(targetCall.id, 'rejected', duration: 0);
                                if (success) {
                                  print('[IncomingCallScreen] ✅ Call status updated to rejected');
                                  
                                  // Notify all listeners that call history changed
                                  print('[IncomingCallScreen] 📡 Broadcasting CALL_HISTORY_UPDATED notification');
                                  try {
                                    ChatWebSocketService().sendCallSignal('CALL_HISTORY_UPDATED', {
                                      'type': 'CALL_STATUS_CHANGED',
                                      'callId': targetCall.id,
                                      'status': 'rejected',
                                    });
                                  } catch (e) {
                                    print('[IncomingCallScreen] ⚠️ Failed to broadcast: $e');
                                  }
                                } else {
                                  print('[IncomingCallScreen] ❌ Failed to update call status');
                                }
                              } else {
                                print('[IncomingCallScreen] ⚠️ Call not found in history for channel: $channel');
                              }
                            } catch (e) {
                              print('[IncomingCallScreen] ⚠️ Error updating call status: $e');
                            }
                            
                            try {
                              CallStateManager().endCall();
                            } catch (_) {}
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
                        const SizedBox(height: 12),
                        Text(
                          'Decline',
                          style: TextStyle(
                            fontSize: 14,
                            color: theme.colorScheme.onBackground.withOpacity(0.7),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    
                    // Accept button
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () async {
                            print('\n\n===== [IncomingCallScreen] ACCEPT BUTTON PRESSED =====');
                            print('[IncomingCallScreen] 🟢 onPressed callback FIRED');
                            FlutterRingtonePlayer().stop();
                            final myId = _myUserId != 0
                                ? _myUserId
                                : await ApiService.getUserId();
                            print('[IncomingCallScreen] 🟢 myId=$myId fromUserId=$fromUserId channel=$channel');
                            // Send accept signal to backend
                            print('[IncomingCallScreen] ✅ Calling sendCallAccept with isVideo=$isVideo');
                            CallSignalingService().sendCallAccept(
                                fromUserId: myId ?? 0,
                                toUserId: fromUserId,
                                channelName: channel,
                                isVideo: isVideo);
                            print('[IncomingCallScreen] ✅ sendCallAccept completed');
                            // Update global state only. UI will react to CallStateManager changes.
                            try {
                              print('[IncomingCallScreen] ✅ Calling setInCall with payload=$payload');
                              CallStateManager().setInCall(widget.payload);
                              print('[IncomingCallScreen] ✅ setInCall completed');
                            } catch (e) {
                              print('[IncomingCallScreen] ❌ setInCall error: $e');
                            }
                          },
                          child: Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.green,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.green.withOpacity(0.4),
                                  blurRadius: 15,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.call,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Accept',
                          style: TextStyle(
                            fontSize: 14,
                            color: theme.colorScheme.onBackground.withOpacity(0.7),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}