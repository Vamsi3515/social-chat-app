import 'dart:async';

import '../services/chat_websocket_service.dart';
import '../services/api_service.dart';
import '../services/call_api.dart';
import '../services/user_profile_cache.dart';
import '../state/call_state_manager.dart';

class CallSignalingService {
  static final CallSignalingService _instance =
      CallSignalingService._internal();
  factory CallSignalingService() {
    print('[CallSignalingService] ✅ getInstance called');
    return _instance;
  }

  // Legacy streams for UI modules that still subscribe to signaling events.
  final StreamController<Map<String, dynamic>> _acceptController =
      StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _rejectController =
      StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _endController =
      StreamController.broadcast();

  // Cache userId to avoid async calls in the notification handler
  int? _cachedUserId;

  Stream<Map<String, dynamic>> get onAccept => _acceptController.stream;
  Stream<Map<String, dynamic>> get onReject => _rejectController.stream;
  Stream<Map<String, dynamic>> get onEnd => _endController.stream;

  CallSignalingService._internal() {
    print('\n\n===== [CallSignalingService] ===== CONSTRUCTOR CALLED =====');

    // Cache the current user ID for use in the notification handler
    _initializeUserId();

    // Subscribe to websocket notifications and update CallStateManager only.
    void notificationHandler(Map<String, dynamic> notif) {
      print('[CallSignalingService] 📥 notificationHandler CALLED');
      print('[CallSignalingService] 📥 notif=$notif');
      try {
        final type = notif['type'] as String? ?? '';
        final payload = (notif['payload'] is Map<String, dynamic>)
            ? notif['payload'] as Map<String, dynamic>
            : <String, dynamic>{};
        final cm = CallStateManager();
        print('[CallSignalingService] 📥 type=$type payload=$payload');
        print(
            '[CallSignalingService] 📨 NOTIFICATION RECEIVED type=$type currentState=${cm.currentState}');

        if (type == 'CALL_INVITE') {
          print('[CallSignalingService] 📨 CALL_INVITE handler branch');
          // Only set incoming if we're currently idle
          if (cm.currentState == CallState.idle) {
            print(
                '[CallSignalingService] ✅ state is idle, applying incoming call -> setIncomingCall');
            
            // 🔄 PRE-FETCH caller's profile for instant display
            final fromUserId = payload['fromUserId'] as int?;
            if (fromUserId != null && fromUserId > 0) {
              print('[CallSignalingService] 🔄 Pre-fetching profile for caller userId=$fromUserId');
              UserProfileCache().prefetchProfile(fromUserId).ignore();
            }
            
            cm.setIncomingCall(payload);
            print('[CallSignalingService] ✅ setIncomingCall completed');
          } else {
            print(
                '[CallSignalingService] ❌ ignored CALL_INVITE because currentState=${cm.currentState} (need idle)');
          }
        } else if (type == 'CALL_ACCEPT') {
          print(
              '[CallSignalingService] 📞 CALL_ACCEPT handler branch | currentState=${cm.currentState}');
          // Only transition to inCall if we initiated an outgoing call
          if (cm.currentState == CallState.outgoingCalling) {
            print(
                '[CallSignalingService] ✅ state is outgoingCalling, transitioning to inCall');
            cm.setInCall(payload);
            print('[CallSignalingService] ✅ setInCall completed');
          } else {
            print(
                '[CallSignalingService] ❌ Ignoring CALL_ACCEPT, not in outgoingCalling state (current=${cm.currentState})');
          }
          try {
            _acceptController.add(payload);
          } catch (_) {}
        } else if (type == 'CALL_REJECT' || type == 'CALL_END') {
          print(
              '[CallSignalingService] 📵 CALL_REJECT or CALL_END handler branch');
          cm.endCall();
          try {
            if (type == 'CALL_REJECT') _rejectController.add(payload);
            if (type == 'CALL_END') _endController.add(payload);
          } catch (_) {}
        } else {
          print(
              '[CallSignalingService] ⚠️ UNKNOWN type=$type (not CALL_INVITE/ACCEPT/REJECT/END)');
        }
      } catch (e) {
        print('[CallSignalingService] ❌ notificationHandler error: $e');
        print('[CallSignalingService] ❌ Stack: ${StackTrace.current}');
      }
    }

    // Register notification handler via ChatWebSocketService.
    // subscribeToNotifications adds the handler to a list. The actual STOMP subscription
    // happens in ChatWebSocketService._onConnect() which is triggered when the websocket connects.
    print('[CallSignalingService] 🔄 Creating notification handler function');
    try {
      final ws = ChatWebSocketService();
      print('[CallSignalingService] 🔄 Got ChatWebSocketService instance');
      ws.subscribeToNotifications(notificationHandler);
      print(
          '[CallSignalingService] ✅✅✅ SUCCESSFULLY registered notification handler ✅✅✅');
      print(
          '[CallSignalingService] ✅ This device will now receive ALL notifications');
    } catch (e, st) {
      print('[CallSignalingService] ❌❌❌ CRITICAL ERROR during init: $e');
      print('[CallSignalingService] ❌ Stack trace: $st');
    }
    print('[CallSignalingService] ===== CONSTRUCTOR COMPLETE =====\n');
  }

  // Initialize userId asynchronously
  Future<void> _initializeUserId() async {
    try {
      _cachedUserId = await ApiService.getUserId();
      print('[CallSignalingService] 📌 Cached userId=$_cachedUserId');
    } catch (e) {
      print('[CallSignalingService] ⚠️ Could not cache userId: $e');
    }
  }

  void sendCallInvite(
      {required int fromUserId,
      required int toUserId,
      required String channelName,
      required bool isVideo}) {
    print('[CallSignalingService] 📤 sendCallInvite CALLED');
    
    final cm = CallStateManager();
    if (cm.currentState != CallState.idle &&
        cm.currentState != CallState.outgoingCalling) {
      print('[CallSignalingService] ❌ BLOCKED duplicate CALL_INVITE - state=${cm.currentState}');
      return;
    }
    
    print(
        '[CallSignalingService] 📤 fromUserId=$fromUserId toUserId=$toUserId channelName=$channelName isVideo=$isVideo');
    
    // 🔄 PRE-FETCH recipient's profile for instant display
    print('[CallSignalingService] 🔄 Pre-fetching profile for recipient userId=$toUserId');
    UserProfileCache().prefetchProfile(toUserId).ignore();
    
    final payload = {
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'channelName': channelName,
      'isVideo': isVideo,
    };
    print('[CallSignalingService] 📤 payload=$payload');
    print(
        '[CallSignalingService] 📤 calling ChatWebSocketService().sendCallSignal()');
    ChatWebSocketService().sendCallSignal('CALL_INVITE', payload);
    
    // Log the call ONCE when initiated with status "initiated"
    _logCall(fromUserId, toUserId, channelName, isVideo, 'initiated');
    
    print('[CallSignalingService] ✅ sendCallInvite COMPLETED');
  }

  void sendCallAccept(
      {required int fromUserId,
      required int toUserId,
      required String channelName,
      required bool isVideo}) {
    print('[CallSignalingService] 📤 sendCallAccept CALLED');
    print(
        '[CallSignalingService] 📤 fromUserId=$fromUserId toUserId=$toUserId channelName=$channelName isVideo=$isVideo');
    final payload = {
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'channelName': channelName,
      'isVideo': isVideo
    };
    print('[CallSignalingService] 📤 calling sendCallSignal CALL_ACCEPT');
    ChatWebSocketService().sendCallSignal('CALL_ACCEPT', payload);
    print('[CallSignalingService] ✅ sendCallAccept COMPLETED');
  }

  void sendCallReject(
      {required int fromUserId,
      required int toUserId,
      required String channelName}) {
    print('[CallSignalingService] 📤 sendCallReject CALLED');
    final payload = {
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'channelName': channelName
    };
    print('[CallSignalingService] 📤 calling sendCallSignal CALL_REJECT');
    ChatWebSocketService().sendCallSignal('CALL_REJECT', payload);
    
    // Update the call status to "rejected" (instead of logging again)
    // The call was already logged when the invite was sent
    print('[CallSignalingService] ✅ sendCallReject COMPLETED');
  }

  void sendCallEnd(
      {required int fromUserId,
      required int toUserId,
      required String channelName}) {
    print('[CallSignalingService] 📤 sendCallEnd CALLED');
    final payload = {
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'channelName': channelName
    };
    print('[CallSignalingService] 📤 calling sendCallSignal CALL_END');
    ChatWebSocketService().sendCallSignal('CALL_END', payload);
    print('[CallSignalingService] ✅ sendCallEnd COMPLETED');
  }

  // Helper method to log calls to backend
  Future<void> _logCall(int fromUserId, int toUserId, String channelName, bool isVideo, String status, {int duration = 0}) async {
    try {
      await CallApi.logCall({
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'channelName': channelName,
        'isVideo': isVideo,
      });
      print('[CallSignalingService] ✅ Call logged: fromUserId=$fromUserId toUserId=$toUserId status=$status');
    } catch (e) {
      print('[CallSignalingService] ❌ Failed to log call: $e');
    }
  }

  // Log call end with duration
  Future<void> updateCallEnded({
    required int fromUserId,
    required int toUserId,
    required String channelName,
    required bool isVideo,
    required int durationSeconds,
  }) async {
    try {
      await CallApi.logCall({
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'channelName': channelName,
        'isVideo': isVideo,
        'durationSeconds': durationSeconds,
      });
      print('[CallSignalingService] ✅ Call ended logged: fromUserId=$fromUserId toUserId=$toUserId duration=${durationSeconds}s');
    } catch (e) {
      print('[CallSignalingService] ❌ Failed to log call end: $e');
    }
  }
}
