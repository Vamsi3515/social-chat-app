import 'package:flutter/foundation.dart';

enum CallState { IDLE, OUTGOING_CALLING, INCOMING_RINGING, IN_CALL, ENDED }

class CallStateManager extends ChangeNotifier {
  static final CallStateManager _instance = CallStateManager._internal();
  factory CallStateManager() => _instance;

  CallStateManager._internal();

  CallState _state = CallState.IDLE;
  Map<String, dynamic>? _payload;

  CallState get state => _state;
  Map<String, dynamic>? get payload => _payload;

  void _update(CallState s, [Map<String, dynamic>? p]) {
    _state = s;
    _payload = p;
    notifyListeners();
  }

  // Called when an incoming invite is received via WebSocket
  void setIncomingInvite(Map<String, dynamic> payload) {
    _update(CallState.INCOMING_RINGING, payload);
  }

  // Caller started an outgoing invite
  void setOutgoingCalling(Map<String, dynamic>? payload) {
    _update(CallState.OUTGOING_CALLING, payload);
  }

  // User accepted the incoming call (UI action)
  void accept() {
    _update(CallState.IN_CALL, _payload);
  }

  // Compatibility helper: set in-call state with explicit payload
  void setInCall(Map<String, dynamic>? payload) {
    _update(CallState.IN_CALL, payload ?? _payload);
  }

  // User rejected the incoming call (UI action)
  void reject() {
    _update(CallState.ENDED, _payload);
  }

  // Compatibility helper: end the call (alias)
  void endCall() {
    _update(CallState.ENDED, _payload);
  }

  // Call ended
  void end() {
    _update(CallState.ENDED, _payload);
  }

  // Reset to idle
  void reset() {
    _update(CallState.IDLE, null);
  }
}
