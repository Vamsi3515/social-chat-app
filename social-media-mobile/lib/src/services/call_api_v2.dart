import 'dart:convert';
import '../services/chat_websocket_service.dart';

/// API to send call signaling events through WebSocket
class CallAPI {
  static final CallAPI _instance = CallAPI._internal();
  factory CallAPI() => _instance;
  CallAPI._internal();

  /// Send CALL_INVITE to receiver
  Future<void> sendCallInvite({
    required int toUserId,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final chatWs = ChatWebSocketService();
      if (!chatWs.isConnected) {
        print('[CallAPI] ✗ WebSocket not connected, cannot send CALL_INVITE');
        throw Exception('WebSocket not connected');
      }

      final callPayload = {
        'toUserId': toUserId,
        ...payload,
      };

      print('[CallAPI] >>>> Sending CALL_INVITE to user $toUserId');
      await chatWs.sendCallSignal('CALL_INVITE', callPayload);
      print('[CallAPI] ✓ CALL_INVITE sent');
    } catch (e) {
      print('[CallAPI] ✗ Error sending CALL_INVITE: $e');
      rethrow;
    }
  }

  /// Send CALL_ACCEPT to caller
  Future<void> sendCallAccept({
    required int toUserId,
    required bool isVideo,
  }) async {
    try {
      final chatWs = ChatWebSocketService();
      if (!chatWs.isConnected) {
        print('[CallAPI] ✗ WebSocket not connected, cannot send CALL_ACCEPT');
        throw Exception('WebSocket not connected');
      }

      final payload = {
        'toUserId': toUserId,
        'isVideo': isVideo,
      };

      print('[CallAPI] >>>> Sending CALL_ACCEPT to user $toUserId with isVideo=$isVideo');
      await chatWs.sendCallSignal('CALL_ACCEPT', payload);
      print('[CallAPI] ✓ CALL_ACCEPT sent');
    } catch (e) {
      print('[CallAPI] ✗ Error sending CALL_ACCEPT: $e');
      rethrow;
    }
  }

  /// Send CALL_REJECT to caller
  Future<void> sendCallReject({
    required int toUserId,
  }) async {
    try {
      final chatWs = ChatWebSocketService();
      if (!chatWs.isConnected) {
        print('[CallAPI] ✗ WebSocket not connected, cannot send CALL_REJECT');
        throw Exception('WebSocket not connected');
      }

      final payload = {
        'toUserId': toUserId,
      };

      print('[CallAPI] >>>> Sending CALL_REJECT to user $toUserId');
      await chatWs.sendCallSignal('CALL_REJECT', payload);
      print('[CallAPI] ✓ CALL_REJECT sent');
    } catch (e) {
      print('[CallAPI] ✗ Error sending CALL_REJECT: $e');
      rethrow;
    }
  }

  /// Send CALL_END to remote user
  Future<void> sendCallEnd({
    required int toUserId,
  }) async {
    try {
      final chatWs = ChatWebSocketService();
      if (!chatWs.isConnected) {
        print('[CallAPI] ✗ WebSocket not connected, cannot send CALL_END');
        throw Exception('WebSocket not connected');
      }

      final payload = {
        'toUserId': toUserId,
      };

      print('[CallAPI] >>>> Sending CALL_END to user $toUserId');
      await chatWs.sendCallSignal('CALL_END', payload);
      print('[CallAPI] ✓ CALL_END sent');
    } catch (e) {
      print('[CallAPI] ✗ Error sending CALL_END: $e');
      rethrow;
    }
  }
}
