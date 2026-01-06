import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import 'package:stomp_dart_client/stomp_frame.dart';
import '../config/api_config.dart';
import '../models/message.dart';

/// ChatService handles all real-time messaging over WebSocket
/// Features:
/// - Real-time message sending and receiving
/// - Optimistic updates with server reconciliation
/// - Read receipts and typing indicators
/// - Conversation management
/// - Extensive debug logging
class ChatService {
  static final ChatService _instance = ChatService._internal();

  late StompClient _stompClient;
  bool _isConnected = false;
  String? _currentUserId;
  String? _currentUsername;
  String? _currentProfilePic;

  // StreamControllers for different event types
  final _messageStreamController = StreamController<Message>.broadcast();
  final _typingStreamController = StreamController<TypingEvent>.broadcast();
  final _readReceiptStreamController = StreamController<ReadReceipt>.broadcast();
  final _connectionStatusStreamController = StreamController<bool>.broadcast();

  // Store pending message confirmations
  final Map<String, Message> _pendingMessages = {};

  factory ChatService() {
    return _instance;
  }

  ChatService._internal() {
    _debugLog('🔧 ChatService initialized');
  }

  /// Initialize ChatService with user information
  Future<void> initialize({
    required String userId,
    required String username,
    String? profilePic,
  }) async {
    _debugLog('🚀 Initializing ChatService for user: $userId ($username)');
    _currentUserId = userId;
    _currentUsername = username;
    _currentProfilePic = profilePic;

    _initializeWebSocket();
  }

  /// Initialize WebSocket connection
  void _initializeWebSocket() {
    _debugLog('🔌 Creating STOMP WebSocket client...');

    _stompClient = StompClient(
      config: StompConfig(
        url: ApiConfig.wsUrl,
        onConnect: _onWebSocketConnect,
        onDisconnect: _onWebSocketDisconnect,
        onStompError: _onWebSocketError,
        onWebSocketError: _onWebSocketError,
        connectionTimeout: const Duration(seconds: 5),
        heartbeatOutgoing: const Duration(seconds: 30),
        heartbeatIncoming: const Duration(seconds: 30),
        reconnectDelay: const Duration(seconds: 3),
        beforeConnect: () async {
          _debugLog('⏳ Before connect - preparing headers');
        },
      ),
    );

    _debugLog('✅ STOMP client configured, initiating connection...');
    _stompClient.activate();
  }

  /// Called when WebSocket connects successfully
  void _onWebSocketConnect(StompFrame connectFrame) {
    _debugLog('🟢 WebSocket CONNECTED');
    _isConnected = true;
    _connectionStatusStreamController.add(true);

    // Subscribe to receive messages for current user
    _subscribeToMessages();

    // Subscribe to receive read receipts and notifications
    _subscribeToNotifications();

    // Subscribe to typing notifications
    _subscribeToTypingIndicators();
  }

  /// Called when WebSocket disconnects
  void _onWebSocketDisconnect(StompFrame disconnectFrame) {
    _debugLog('🔴 WebSocket DISCONNECTED');
    _isConnected = false;
    _connectionStatusStreamController.add(false);
  }

  /// Called on WebSocket errors
  void _onWebSocketError(dynamic error) {
    _debugLog('❌ WebSocket ERROR: $error', isError: true);
    _isConnected = false;
    _connectionStatusStreamController.add(false);
  }

  /// Subscribe to incoming messages
  void _subscribeToMessages() {
    _debugLog('👂 Subscribing to /user/$_currentUserId/queue/messages');

    _stompClient.subscribe(
      destination: '/user/$_currentUserId/queue/messages',
      headers: {},
      callback: (frame) {
        _debugLog('📥 Message received on /queue/messages');
        try {
          if (frame.body != null && frame.body!.isNotEmpty) {
            final messageData = jsonDecode(frame.body!);
            _debugLog('📨 Decoded message: ${messageData['id']} from ${messageData['senderId']}');

            final message = Message.fromJson(messageData);

            // If this was an optimistic message we sent, update it with server ID
            if (message.clientMessageId != null &&
                _pendingMessages.containsKey(message.clientMessageId)) {
              _debugLog(
                '♻️ Reconciling optimistic message ${message.clientMessageId} → server ID ${message.id}',
              );
              _pendingMessages.remove(message.clientMessageId);
            }

            // Emit the message to listeners
            _messageStreamController.add(message);
            _debugLog('✅ Message emitted to listeners');
          }
        } catch (e) {
          _debugLog('❌ Error parsing message: $e', isError: true);
        }
      },
    );
  }

  /// Subscribe to notifications (read receipts, delivery confirmations)
  void _subscribeToNotifications() {
    _debugLog('👂 Subscribing to /user/$_currentUserId/queue/notifications');

    _stompClient.subscribe(
      destination: '/user/$_currentUserId/queue/notifications',
      headers: {},
      callback: (frame) {
        _debugLog('📥 Notification received on /queue/notifications');
        try {
          if (frame.body != null && frame.body!.isNotEmpty) {
            final notificationData = jsonDecode(frame.body!);
            final type = notificationData['type'];

            _debugLog('📌 Notification type: $type');

            switch (type) {
              case 'read_receipt':
                _handleReadReceipt(notificationData);
                break;
              case 'read_receipts':
                _handleBulkReadReceipts(notificationData);
                break;
              case 'new_conversation':
                _debugLog('🆕 New conversation notification from ${notificationData['userId']}');
                break;
              default:
                _debugLog('⚠️ Unknown notification type: $type');
            }
          }
        } catch (e) {
          _debugLog('❌ Error parsing notification: $e', isError: true);
        }
      },
    );
  }

  /// Subscribe to typing indicators
  void _subscribeToTypingIndicators() {
    _debugLog('👂 Subscribing to /user/$_currentUserId/queue/typing');

    _stompClient.subscribe(
      destination: '/user/$_currentUserId/queue/typing',
      headers: {},
      callback: (frame) {
        _debugLog('⌨️ Typing indicator received');
        try {
          if (frame.body != null && frame.body!.isNotEmpty) {
            final data = jsonDecode(frame.body!);
            final typingEvent = TypingEvent(
              userId: data['fromUserId']?.toString() ?? '',
              isTyping: data['isTyping'] ?? false,
            );
            _typingStreamController.add(typingEvent);
            _debugLog('⌨️ Typing event: ${typingEvent.userId} isTyping=${typingEvent.isTyping}');
          }
        } catch (e) {
          _debugLog('❌ Error parsing typing indicator: $e', isError: true);
        }
      },
    );
  }

  /// Handle single read receipt
  void _handleReadReceipt(Map<String, dynamic> data) {
    _debugLog('📖 Read receipt: message ${data['messageIds']} read by ${data['fromUserId']}');
    try {
      final readReceipt = ReadReceipt(
        messageIds: [(data['messageIds'] as List?)?.first ?? 0],
        fromUserId: data['fromUserId']?.toString() ?? '',
        timestamp: DateTime.now(),
      );
      _readReceiptStreamController.add(readReceipt);
    } catch (e) {
      _debugLog('❌ Error handling read receipt: $e', isError: true);
    }
  }

  /// Handle bulk read receipts
  void _handleBulkReadReceipts(Map<String, dynamic> data) {
    _debugLog('📖 Bulk read receipts: ${(data['messageIds'] as List?)?.length} messages');
    try {
      final messageIds = (data['messageIds'] as List?)
              ?.map((id) => int.tryParse(id.toString()) ?? 0)
              .toList() ??
          [];
      final readReceipt = ReadReceipt(
        messageIds: messageIds,
        fromUserId: data['fromUserId']?.toString() ?? '',
        timestamp: DateTime.now(),
      );
      _readReceiptStreamController.add(readReceipt);
    } catch (e) {
      _debugLog('❌ Error handling bulk read receipts: $e', isError: true);
    }
  }

  /// Send a message via WebSocket
  Future<Message> sendMessage({
    required int recipientId,
    required String content,
    String? mediaUrl,
  }) async {
    if (!_isConnected) {
      _debugLog('❌ WebSocket not connected, cannot send message', isError: true);
      throw Exception('WebSocket connection not established');
    }

    // Create optimistic message (client-generated ID)
    final clientMessageId = DateTime.now().millisecondsSinceEpoch.toString();
    final optimisticMessage = Message(
      id: 0, // Will be assigned by server
      clientMessageId: clientMessageId,
      senderId: int.parse(_currentUserId!),
      senderName: _currentUsername ?? 'Me',
      senderProfilePic: _currentProfilePic,
      recipientId: recipientId,
      content: content,
      mediaUrl: mediaUrl,
      status: MessageStatus.sending,
      createdAt: DateTime.now().toUtc(),
      isRead: false,
    );

    _debugLog(
      '💬 Sending message: clientId=$clientMessageId, to=$recipientId, content="${content.substring(0, min(50, content.length))}"...',
    );

    // Store pending message for reconciliation
    _pendingMessages[clientMessageId] = optimisticMessage;

    // Emit optimistic update immediately (for instant UI feedback)
    _messageStreamController.add(optimisticMessage);
    _debugLog('✨ Optimistic message emitted to UI');

    // Send to server via WebSocket
    final messagePayload = {
      'receiverId': recipientId,
      'content': content,
      'mediaUrl': mediaUrl,
      'clientMessageId': clientMessageId,
    };

    try {
      _debugLog('📤 Sending via /app/chat.send: ${jsonEncode(messagePayload)}');
      _stompClient.send(
        destination: '/app/chat.send',
        body: jsonEncode(messagePayload),
        headers: {
          'content-type': 'application/json',
        },
      );
      _debugLog('✅ WebSocket send() called successfully');
    } catch (e) {
      _debugLog('❌ Error sending via WebSocket: $e', isError: true);
      // Update optimistic message status to indicate failure
      _messageStreamController.add(
        optimisticMessage.copyWith(status: MessageStatus.sent),
      );
      rethrow;
    }

    // Return optimistic message (UI will be updated when server response arrives)
    return optimisticMessage;
  }

  /// Mark a message as read
  Future<void> markMessageAsRead(int messageId) async {
    _debugLog('📖 Marking message $messageId as read');

    try {
      _stompClient.send(
        destination: '/app/chat.markRead',
        body: jsonEncode({
          'messageId': messageId,
        }),
        headers: {
          'content-type': 'application/json',
        },
      );
      _debugLog('✅ Mark as read sent for message $messageId');
    } catch (e) {
      _debugLog('❌ Error marking message as read: $e', isError: true);
    }
  }

  /// Send typing indicator
  void sendTypingIndicator({
    required int recipientId,
    required bool isTyping,
  }) {
    if (!_isConnected) return;

    _debugLog('⌨️ Sending typing indicator: isTyping=$isTyping to $recipientId');

    try {
      _stompClient.send(
        destination: '/app/chat.typing',
        body: jsonEncode({
          'receiverId': recipientId,
          'isTyping': isTyping,
        }),
        headers: {
          'content-type': 'application/json',
        },
      );
    } catch (e) {
      _debugLog('❌ Error sending typing indicator: $e', isError: true);
    }
  }

  // Streams for listeners

  /// Stream of incoming messages
  Stream<Message> get messageStream => _messageStreamController.stream;

  /// Stream of typing indicators
  Stream<TypingEvent> get typingStream => _typingStreamController.stream;

  /// Stream of read receipts
  Stream<ReadReceipt> get readReceiptStream => _readReceiptStreamController.stream;

  /// Stream of connection status changes
  Stream<bool> get connectionStatusStream => _connectionStatusStreamController.stream;

  /// Check if connected
  bool get isConnected => _isConnected;

  /// Disconnect and cleanup
  void disconnect() {
    _debugLog('👋 Disconnecting ChatService');
    _stompClient.deactivate();
    _isConnected = false;
  }

  /// Cleanup resources
  void dispose() {
    _debugLog('🧹 Disposing ChatService');
    disconnect();
    _messageStreamController.close();
    _typingStreamController.close();
    _readReceiptStreamController.close();
    _connectionStatusStreamController.close();
  }

  /// Debug logging helper
  void _debugLog(String message, {bool isError = false}) {
    final timestamp = DateTime.now().toIso8601String().split('T')[1];
    final prefix = isError ? '🔴 ERROR' : '📱 CHAT';
    if (kDebugMode) {
      print('[$prefix $timestamp] $message');
    }
  }
}

/// Helper classes for typed events

class TypingEvent {
  final String userId;
  final bool isTyping;

  TypingEvent({required this.userId, required this.isTyping});
}

class ReadReceipt {
  final List<int> messageIds;
  final String fromUserId;
  final DateTime timestamp;

  ReadReceipt({
    required this.messageIds,
    required this.fromUserId,
    required this.timestamp,
  });
}

/// Helper function
int min(int a, int b) => a < b ? a : b;
