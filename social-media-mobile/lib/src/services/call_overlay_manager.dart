import 'package:flutter/material.dart';
import '../navigation/root_navigator_key.dart';
import '../screens/calls/incoming_call_screen.dart';
import 'call_state_manager.dart';

class CallOverlayManager {
  static final CallOverlayManager _instance = CallOverlayManager._internal();
  factory CallOverlayManager() => _instance;

  bool _overlayShown = false;

  CallOverlayManager._internal() {
    print('[CallOverlayManager] INITIALIZED - listening to CallStateManager');
    // React to call state changes rather than raw invite stream
    CallStateManager().addListener(_onStateChanged);
  }

  void _onStateChanged() {
    final state = CallStateManager().state;
    final payload = CallStateManager().payload;
    try {
      if (state == CallState.INCOMING_RINGING && !_overlayShown) {
        _overlayShown = true;
        rootNavigatorKey.currentState?.push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => IncomingCallScreen(payload: payload ?? {}),
          ),
        );
      } else if ((state == CallState.IN_CALL || state == CallState.ENDED) && _overlayShown) {
        // Dismiss overlay when call accepted or ended
        try {
          rootNavigatorKey.currentState?.maybePop();
        } catch (_) {}
        _overlayShown = false;
      }
    } catch (e) {
      print('[CallOverlayManager] state change handling failed: $e');
    }
  }
}
