import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../state/call_state_manager.dart';
import '../navigation/root_navigator_key.dart';
import '../screens/call_screen.dart';
import '../screens/calls/calling_loader_screen.dart';
import '../screens/calls/incoming_call_screen.dart';

/// Manages call screen navigation by listening to CallStateManager
/// Shows call screens using Navigator.push - NO OVERLAY APPROACH
class CallOverlayManager {
  static final CallOverlayManager _instance = CallOverlayManager._internal();
  factory CallOverlayManager() => _instance;

  CallOverlayManager._internal() {
    // Listen to CallStateManager and show/hide call screens accordingly
    CallStateManager().addListener(_onCallStateChanged);
  }

  bool _isCallScreenVisible = false;

  void _onCallStateChanged() {
    final callState = CallStateManager().currentState;
    final payload = CallStateManager().activeCallPayload;

    print('[CallOverlayManager] 🎬 Call state changed: $callState');

    if (callState == CallState.idle || callState == CallState.ended) {
      // Call ended - dismiss call screen if visible
      // Use post-frame callback to avoid popping during notifyListeners()
      if (_isCallScreenVisible && rootNavigatorKey.currentContext != null) {
        print('[CallOverlayManager] 📵 Call ended - scheduling pop for next frame');
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (rootNavigatorKey.currentContext != null && _isCallScreenVisible) {
            print('[CallOverlayManager] 🔙 Popping call screen now');
            Navigator.of(rootNavigatorKey.currentContext!).pop();
            _isCallScreenVisible = false;
          }
        });
      }
    } else if (!_isCallScreenVisible && rootNavigatorKey.currentContext != null) {
      // Call started - show call screen
      _showCallScreen(callState, payload);
    }
  }

  void _showCallScreen(CallState callState, Map<String, dynamic>? payload) {
    if (payload == null || rootNavigatorKey.currentContext == null) return;

    print('[CallOverlayManager] 📱 Showing call screen for state: $callState');

    final context = rootNavigatorKey.currentContext!;
    Widget callScreen;

    switch (callState) {
      case CallState.outgoingCalling:
        callScreen = CallingLoaderScreen(payload: payload);
        break;
      case CallState.incomingRinging:
        callScreen = IncomingCallScreen(payload: payload);
        break;
      case CallState.inCall:
        final remoteUserId = payload['toUserId'] as int? ?? payload['fromUserId'] as int? ?? 0;
        final channelName = payload['channelName'] as String? ?? '';
        final isVideo = payload['isVideo'] as bool? ?? false;
        callScreen = CallScreen(
          otherUserId: remoteUserId,
          channelName: channelName,
          isVideo: isVideo,
        );
        break;
      default:
        return;
    }

    _isCallScreenVisible = true;
    
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => callScreen,
      ),
    ).then((_) {
      // When screen is popped manually, update flag
      _isCallScreenVisible = false;
      
      // 🔥 FIX: Don't reset if call is minimized - user wants it to continue in background
      final callManager = CallStateManager();
      if (callManager.currentState != CallState.idle && !callManager.isMinimized) {
        print('[CallOverlayManager] 🔴 Screen popped without minimize - resetting call state');
        callManager.reset();
      } else if (callManager.isMinimized) {
        print('[CallOverlayManager] 📱 Screen popped with minimize - keeping call state active');
      }
    });
  }

  void dispose() {
    CallStateManager().removeListener(_onCallStateChanged);
  }
}
