import 'dart:async';

import '../services/chat_websocket_service.dart';
import '../state/call_state_manager.dart';

class CallSignalingService {
  static final CallSignalingService _instance = CallSignalingService._internal();
  factory CallSignalingService() => _instance;

  // Legacy streams for UI modules that still subscribe to signaling events.
  final StreamController<Map<String, dynamic>> _acceptController = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _rejectController = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _endController = StreamController.broadcast();

  Stream<Map<String, dynamic>> get onAccept => _acceptController.stream;
  Stream<Map<String, dynamic>> get onReject => _rejectController.stream;
  Stream<Map<String, dynamic>> get onEnd => _endController.stream;

  CallSignalingService._internal() {
    // Subscribe to websocket notifications and update CallStateManager only.
    void notificationHandler(Map<String, dynamic> notif) {
      try {
        final type = notif['type'] as String? ?? '';
        final payload = (notif['payload'] is Map<String, dynamic>) ? notif['payload'] as Map<String, dynamic> : <String, dynamic>{};
        final cm = CallStateManager();
        print('[CallSignalingService] notif type=$type payload=$payload currentState=${cm.currentState}');

        if (type == 'CALL_INVITE') {
          // Only set incoming if we're currently idle
          if (cm.currentState == CallState.idle) {
            print('[CallSignalingService] applying incoming call -> setIncomingCall');
            cm.setIncomingCall(payload);
          } else {
            print('[CallSignalingService] ignored CALL_INVITE because currentState=${cm.currentState}');
          }
        } else if (type == 'CALL_ACCEPT') {
          // Only transition to inCall if we initiated an outgoing call
          if (cm.currentState == CallState.outgoingCalling) {
            cm.setInCall(payload);
          }
          try {
            _acceptController.add(payload);
          } catch (_) {}
        } else if (type == 'CALL_REJECT' || type == 'CALL_END') {
          cm.endCall();
          try {
            if (type == 'CALL_REJECT') _rejectController.add(payload);
            if (type == 'CALL_END') _endController.add(payload);
          } catch (_) {}
        }
      } catch (e) {
        print('[CallSignalingService] notificationHandler error: $e');
      }
    }

    // Register notification handler via ChatWebSocketService. If connected, subscribe now,
    // otherwise register a connection listener to subscribe on connect.
    try {
      if (ChatWebSocketService().isConnected) {
        ChatWebSocketService().subscribeToNotifications(notificationHandler);
        print('[CallSignalingService] subscribed to notifications (immediate)');
      } else {
        void Function(bool)? connListener;
        connListener = (connected) {
          if (connected) {
            try {
              ChatWebSocketService().subscribeToNotifications(notificationHandler);
              print('[CallSignalingService] subscribed to notifications (on connect)');
            } catch (e) {
              print('[CallSignalingService] subscribe on connect failed: $e');
            }
            try {
              if (connListener != null) ChatWebSocketService().removeConnectionListener(connListener);
            } catch (_) {}
          }
        };
        ChatWebSocketService().addConnectionListener(connListener);
        print('[CallSignalingService] waiting for websocket to subscribe to notifications');
      }
    } catch (e) {
      print('[CallSignalingService] init subscribe error: $e');
    }
  }

  // Keep send helpers that forward to websocket transport. They do NOT update state.
  void sendCallInvite({required int fromUserId, required int toUserId, required String channelName, required bool isVideo}) {
    final payload = {
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'channelName': channelName,
      'isVideo': isVideo,
    };
    ChatWebSocketService().sendCallSignal('CALL_INVITE', payload);
  }

  void sendCallAccept({required int fromUserId, required int toUserId, required String channelName}) {
    final payload = {'fromUserId': fromUserId, 'toUserId': toUserId, 'channelName': channelName};
    ChatWebSocketService().sendCallSignal('CALL_ACCEPT', payload);
  }

  void sendCallReject({required int fromUserId, required int toUserId, required String channelName}) {
    final payload = {'fromUserId': fromUserId, 'toUserId': toUserId, 'channelName': channelName};
    ChatWebSocketService().sendCallSignal('CALL_REJECT', payload);
  }

  void sendCallEnd({required int fromUserId, required int toUserId, required String channelName}) {
    final payload = {'fromUserId': fromUserId, 'toUserId': toUserId, 'channelName': channelName};
    ChatWebSocketService().sendCallSignal('CALL_END', payload);
  }
}
