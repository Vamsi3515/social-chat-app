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
  CallState? _currentVisibleScreenState; // Track which screen is currently shown

  void _onCallStateChanged() {
    final callState = CallStateManager().currentState;
    final payload = CallStateManager().activeCallPayload;
    final isMinimized = CallStateManager().isMinimized;

    print('[CallOverlayManager] 🎬 Call state changed: $callState, isMinimized=$isMinimized, currentVisibleScreen=$_currentVisibleScreenState');

    // Call ended or idle - dismiss call screen if visible
    if (callState == CallState.idle || callState == CallState.ended) {
      if (_isCallScreenVisible && rootNavigatorKey.currentContext != null) {
        print('[CallOverlayManager] 📵 Call ended - scheduling pop for next frame');
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (rootNavigatorKey.currentContext != null && _isCallScreenVisible) {
            print('[CallOverlayManager] 🔙 Popping call screen now');
            Navigator.of(rootNavigatorKey.currentContext!).pop();
            _isCallScreenVisible = false;
            _currentVisibleScreenState = null;
          }
        });
      }
      return;
    }

    // If minimized, don't show any screen
    if (isMinimized) {
      print('[CallOverlayManager] 📱 Call is minimized - not showing screen');
      return;
    }

    // Handle state transitions: if state changed and screen is visible, replace it
    if (_isCallScreenVisible && _currentVisibleScreenState != callState && rootNavigatorKey.currentContext != null) {
      print('[CallOverlayManager] 🔄 Call state changed from $_currentVisibleScreenState to $callState - replacing screen');
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (rootNavigatorKey.currentContext != null && _isCallScreenVisible) {
          // Pop current screen
          Navigator.of(rootNavigatorKey.currentContext!).pop();
          _isCallScreenVisible = false;
          _currentVisibleScreenState = null;
          // Show new screen for new state
          _showCallScreen(callState, payload);
        }
      });
      return;
    }

    // Call active and NOT minimized - show call screen if not already visible
    if (!_isCallScreenVisible && rootNavigatorKey.currentContext != null) {
      print('[CallOverlayManager] 📱 Call active and not minimized - showing call screen');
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
    _currentVisibleScreenState = callState; // Track which screen is showing
    
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => callScreen,
      ),
    ).then((_) {
      // When screen is popped manually, update flag
      print('[CallOverlayManager] 📤 Call screen popped');
      _isCallScreenVisible = false;
      _currentVisibleScreenState = null;
      
      // Only reset if user dismissed screen manually (not via minimize button)
      final callManager = CallStateManager();
      final currentState = callManager.currentState;
      final isMinimized = callManager.isMinimized;
      
      if (isMinimized) {
        print('[CallOverlayManager] 📱 Screen was minimized - keeping call active');
      } else if (currentState != CallState.idle && currentState != CallState.ended) {
        print('[CallOverlayManager] 🔴 Screen dismissed without minimize - ending call');
        callManager.reset();
      }
    });
  }

  void dispose() {
    CallStateManager().removeListener(_onCallStateChanged);
  }
}
