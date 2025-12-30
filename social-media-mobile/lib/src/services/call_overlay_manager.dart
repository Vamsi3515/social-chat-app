import 'package:flutter/material.dart';

/// Lightweight no-op CallOverlayManager.
///
/// The previous overlay implementation auto-displayed the incoming call UI based on
/// signaling and call state. We're removing that behavior to reset the call feature.
/// Keep the class available so other modules can still construct it; it intentionally
/// does not auto-show overlays. Use `showIncoming(...)` to display the incoming UI
/// manually during rebuild.
class CallOverlayManager {
  static final CallOverlayManager _instance = CallOverlayManager._internal();
  factory CallOverlayManager() => _instance;

  CallOverlayManager._internal();

  /// Manually show the incoming call UI. This helper is intentionally simple and
  /// does not depend on CallStateManager. Callers must provide a navigator `context`.
  void showIncoming(BuildContext context, Map<String, dynamic> payload) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black87,
          body: Center(child: Text('Incoming call (placeholder)')),
        ),
      ),
    );
  }
}
