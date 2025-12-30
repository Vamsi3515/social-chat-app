import 'dart:async';

import '../services/chat_websocket_service.dart';
import 'call_state_manager.dart';


class CallSignalingService {
  static final CallSignalingService _instance = CallSignalingService._internal();
  factory CallSignalingService() => _instance;
  CallSignalingService._internal() {
    // Use the authenticated ChatWebSocketService for signaling.
    print('[CallSignalingService] INITIALIZED - init using ChatWebSocketService');

    // Notification handler that routes incoming call signals to streams
    void notificationHandler(Map<String, dynamic> notif) {
      try {
        final type = notif['type'] as String? ?? '';
        final payload = notif['payload'] as Map<String, dynamic>? ?? {};
        if (type == 'CALL_INVITE') {
          print('[CallSignalingService] received CALL_INVITE payload=$payload');
          // Update global call state
          try {
            CallStateManager().setIncomingInvite(payload);
          } catch (_) {}
          _inviteController.add(payload);
        } else if (type == 'CALL_ACCEPT') {
          print('[CallSignalingService] received CALL_ACCEPT payload=$payload');
          try {
            CallStateManager().accept();
          } catch (_) {}
          _acceptController.add(payload);
        } else if (type == 'CALL_REJECT') {
          print('[CallSignalingService] received CALL_REJECT payload=$payload');
          try {
            CallStateManager().reject();
          } catch (_) {}
          _rejectController.add(payload);
        } else if (type == 'CALL_END') {
          print('[CallSignalingService] received CALL_END payload=$payload');
          try {
            CallStateManager().end();
          } catch (_) {}
          _endController.add(payload);
        }
      } catch (e) {
        print('[CallSignalingService] notification parse error: $e');
      }
    }

    // If WebSocket is already connected, subscribe immediately.
    if (ChatWebSocketService().isConnected) {
      ChatWebSocketService().subscribeToNotifications(notificationHandler);
      print('[CallSignalingService] subscribed to notifications (immediate)');
    } else {
      // Otherwise, wait for the websocket to become connected and subscribe once.
      void Function(bool)? connListener;
      connListener = (connected) {
        if (connected) {
          try {
            ChatWebSocketService().subscribeToNotifications(notificationHandler);
            print('[CallSignalingService] subscribed to notifications (on connect)');
          } catch (e) {
            print('[CallSignalingService] subscribe on connect failed: $e');
          }
          // remove this listener after subscribing
          try {
            if (connListener != null) ChatWebSocketService().removeConnectionListener(connListener);
          } catch (_) {}
        }
      };
      ChatWebSocketService().addConnectionListener(connListener);
      print('[CallSignalingService] waiting for websocket to subscribe to notifications');
    }
  }


  final StreamController<Map<String, dynamic>> _inviteController = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _acceptController = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _rejectController = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _endController = StreamController.broadcast();

  Stream<Map<String, dynamic>> get onInvite => _inviteController.stream;
  Stream<Map<String, dynamic>> get onAccept => _acceptController.stream;
  Stream<Map<String, dynamic>> get onReject => _rejectController.stream;
  Stream<Map<String, dynamic>> get onEnd => _endController.stream;

  void sendCallInvite({required int fromUserId, required int toUserId, required String channelName, required bool isVideo}) {
    final payload = {
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'channelName': channelName,
      'isVideo': isVideo,
    };
    print('[CallSignalingService] send CALL_INVITE: $payload');
    ChatWebSocketService().sendCallSignal('CALL_INVITE', payload);
  }

  void sendCallAccept({required int fromUserId, required int toUserId, required String channelName}) {
    final payload = {'fromUserId': fromUserId, 'toUserId': toUserId, 'channelName': channelName};
    print('[CallSignalingService] send CALL_ACCEPT: $payload');
    ChatWebSocketService().sendCallSignal('CALL_ACCEPT', payload);
  }

  void sendCallReject({required int fromUserId, required int toUserId, required String channelName}) {
    final payload = {'fromUserId': fromUserId, 'toUserId': toUserId, 'channelName': channelName};
    print('[CallSignalingService] send CALL_REJECT: $payload');
    ChatWebSocketService().sendCallSignal('CALL_REJECT', payload);
  }

  void sendCallEnd({required int fromUserId, required int toUserId, required String channelName}) {
    final payload = {'fromUserId': fromUserId, 'toUserId': toUserId, 'channelName': channelName};
    print('[CallSignalingService] send CALL_END: $payload');
    ChatWebSocketService().sendCallSignal('CALL_END', payload);
  }

  void dispose() {
    // ChatWebSocketService lifecycle is managed elsewhere; only close controllers here.
    _inviteController.close();
    _acceptController.close();
    _rejectController.close();
    _endController.close();
  }
}
