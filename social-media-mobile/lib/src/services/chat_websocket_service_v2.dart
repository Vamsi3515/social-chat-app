import 'package:stomp_dart_client/stomp.dart';
import 'package:stomp_dart_client/stomp_config.dart';
import 'dart:async';
import 'dart:convert';
import '../config/api_config.dart';
import '../models/message.dart';
import '../state/chat_store.dart';

/// Production-grade real-time chat service with:
/// - Optimistic message updates
/// - Delivery confirmation
/// - Offline message queuing
/// - Message deduplication
class ChatWebSocketService {
  static final ChatWebSocketService _instance = ChatWebSocketService._internal();

  late StompClient _stompClient;
  bool _isConnected = false;
  bool _isConnecting = false;
  ChatStore? _chatStore;
  int _currentUserId = 0;

  // Message tracking: clientMessageId → Message state
  final Map<String, MessageState> _messageStates = {};
  
  // Offline message queue: messages sent while disconnected
  final List<PendingMessage> _offlineQueue = [];

  factory ChatWebSocketService() {
    return _instance;
  }

  ChatWebSocketService._internal();

  bool get isConnected => _isConnected;

  void setChatStore(ChatStore store) {
    _chatStore = store;
  }

  Future<void> connect(String token, int userId) async {
    if (_isConnected || _isConnecting) return;
    _isConnecting = true;
    _currentUserId = userId;

    final wsUrl = ApiConfig.wsUrl;
    final connectHeaders = {'Authorization': 'Bearer $token'};

    _stompClient = StompClient(
      config: StompConfig.SockJS(
        url: wsUrl,
        webSocketConnectHeaders: connectHeaders,
        stompConnectHeaders: connectHeaders,
        onConnect: _onConnect,
        onDisconnect: _onDisconnect,
        onStompError: _onStompError,
        onWebSocketError: _onWebSocketError,
        beforeConnect: () async {
          print('[WS] CONNECTING user=$_currentUserId url=$wsUrl');
        },
      ),
    );

    _stompClient.activate();
  }

  void _onConnect(StompFrame frame) {
    print('[WS] CONNECTED user=$_currentUserId');
    _isConnected = true;
    _isConnecting = false;

    // Subscribe to personal message queue
    _stompClient.subscribe(
      destination: '/user/queue/messages',
      callback: _onMessageReceived,
    );

    // Subscribe to typing indicators
    _stompClient.subscribe(
      destination: '/user/queue/typing',
      callback: _onTypingReceived,
    );

    // Subscribe to notifications (new chats, etc)
    _stompClient.subscribe(
      destination: '/user/queue/notifications',
      callback: _onNotificationReceived,
    );

    // Send any queued messages
    _sendQueuedMessages();
  }

  void _onDisconnect(StompFrame? frame) {
    print('[WS] DISCONNECTED');
    _isConnected = false;
  }

  void _onStompError(StompFrame frame) {
    print('[WS] STOMP ERROR: ${frame.body}');
  }

  void _onWebSocketError(dynamic error) {
    print('[WS] WEBSOCKET ERROR: $error');
    _isConnected = false;
  }

  // ============ MESSAGE SENDING ============

  /// Send a chat message with full delivery tracking
  /// Returns: clientMessageId for correlation
  String sendChatMessage(
    int recipientId,
    String content, {
    String? mediaUrl,
  }) {
    final clientMessageId = _generateClientMessageId();
    final timestamp = DateTime.now().toUtc();

    // Step 1: Create optimistic message
    final optimisticMsg = Message(
      id: 0,
      clientMessageId: clientMessageId,
      senderId: _currentUserId,
      senderName: '',
      senderProfilePic: null,
      recipientId: recipientId,
      content: content,
      mediaUrl: mediaUrl,
      createdAt: timestamp,
      isRead: false,
    );

    // Step 2: Add to chat store immediately (optimistic update)
    _chatStore?.addOptimisticMessage(recipientId, optimisticMsg);

    // Step 3: Track message state
    _messageStates[clientMessageId] = MessageState(
      clientMessageId: clientMessageId,
      status: MessageStatus.sending,
      createdAt: timestamp,
    );

    // Step 4: Send via WebSocket
    _sendViaWebSocket(
      recipientId: recipientId,
      content: content,
      mediaUrl: mediaUrl,
      clientMessageId: clientMessageId,
      timestamp: timestamp,
    );

    print('[CHAT] MESSAGE_SEND clientId=$clientMessageId to=$recipientId');
    return clientMessageId;
  }

  void _sendViaWebSocket({
    required int recipientId,
    required String content,
    String? mediaUrl,
    required String clientMessageId,
    required DateTime timestamp,
  }) {
    if (!_isConnected) {
      // Queue for later
      _offlineQueue.add(
        PendingMessage(
          recipientId: recipientId,
          content: content,
          mediaUrl: mediaUrl,
          clientMessageId: clientMessageId,
          timestamp: timestamp,
        ),
      );
      print('[CHAT] MESSAGE QUEUED (offline) clientId=$clientMessageId');
      return;
    }

    try {
      final payload = {
        'receiverId': recipientId,
        'content': content,
        if (mediaUrl != null) 'mediaUrl': mediaUrl,
        'clientMessageId': clientMessageId,
        'timestamp': timestamp.toIso8601String(),
      };

      _stompClient.send(
        destination: '/app/chat.send',
        body: json.encode(payload),
      );

      _messageStates[clientMessageId]?.status = MessageStatus.sent;
      print('[CHAT] MESSAGE_SENT clientId=$clientMessageId');
    } catch (e) {
      print('[CHAT] MESSAGE_SEND_ERROR clientId=$clientMessageId error=$e');
      _messageStates[clientMessageId]?.status = MessageStatus.failed;
      _messageStates[clientMessageId]?.error = e.toString();
    }
  }

  void _sendQueuedMessages() {
    if (_offlineQueue.isEmpty) return;
    print('[CHAT] SENDING ${_offlineQueue.length} QUEUED MESSAGES');

    for (final pending in _offlineQueue) {
      _sendViaWebSocket(
        recipientId: pending.recipientId,
        content: pending.content,
        mediaUrl: pending.mediaUrl,
        clientMessageId: pending.clientMessageId,
        timestamp: pending.timestamp,
      );
    }
    _offlineQueue.clear();
  }

  // ============ MESSAGE RECEIVING ============

  void _onMessageReceived(StompFrame frame) {
    try {
      final data = jsonDecode(frame.body ?? '{}');
      print('[CHAT] MESSAGE_RECEIVED: $data');

      final message = Message(
        id: data['id'] ?? 0,
        clientMessageId: data['clientMessageId'],
        senderId: data['senderId'] ?? 0,
        senderName: data['senderName'] ?? '',
        senderProfilePic: data['senderProfilePic'],
        recipientId: data['recipientId'] ?? 0,
        content: data['content'] ?? '',
        mediaUrl: data['mediaUrl'],
        createdAt: DateTime.parse(data['createdAt'] ?? DateTime.now().toIso8601String()),
        isRead: data['isRead'] ?? false,
      );

      final chatId = message.senderId; // Use sender's ID as chat identifier

      // If this is a confirmation of our sent message, replace optimistic
      if (message.clientMessageId != null && _messageStates.containsKey(message.clientMessageId)) {
        _messageStates[message.clientMessageId]?.status = MessageStatus.delivered;
        _messageStates[message.clientMessageId]?.serverId = message.id;
        _chatStore?.replaceOptimisticMessage(chatId, message.clientMessageId!, message);
      } else {
        // New incoming message from someone else
        _chatStore?.addMessage(chatId, message);
      }

      // Auto-mark as read if conversation is active
      if (_chatStore?.activeConversationId == chatId) {
        sendMessageRead(chatId, serverMessageIds: [message.id]);
      }
    } catch (e) {
      print('[CHAT] MESSAGE_RECEIVED_ERROR: $e');
    }
  }

  // ============ MESSAGE CONFIRMATION ============

  void sendMessageRead(int chatId, {List<int>? serverMessageIds, List<String>? clientMessageIds}) {
    if (!_isConnected) return;

    try {
      final payload = {
        'type': 'MESSAGE_READ',
        'chatId': chatId,
        'readerId': _currentUserId,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      };
      if (serverMessageIds != null && serverMessageIds.isNotEmpty) {
        payload['messageIds'] = serverMessageIds;
      }
      if (clientMessageIds != null && clientMessageIds.isNotEmpty) {
        payload['clientMessageIds'] = clientMessageIds;
      }

      _stompClient.send(
        destination: '/app/chat.read',
        body: json.encode(payload),
      );
    } catch (e) {
      print('[CHAT] MESSAGE_READ_ERROR: $e');
    }
  }

  // ============ TYPING INDICATORS ============

  void _onTypingReceived(StompFrame frame) {
    try {
      final data = jsonDecode(frame.body ?? '{}');
      _chatStore?.updateTypingStatus(
        data['fromUserId'],
        data['isTyping'] ?? false,
      );
    } catch (e) {
      print('[TYPING] RECEIVED_ERROR: $e');
    }
  }

  void sendTyping(int recipientId, bool isTyping) {
    if (!_isConnected) return;

    try {
      _stompClient.send(
        destination: '/app/chat.typing',
        body: json.encode({
          'receiverId': recipientId,
          'isTyping': isTyping,
        }),
      );
    } catch (e) {
      print('[TYPING] SEND_ERROR: $e');
    }
  }

  // ============ NOTIFICATIONS ============

  void _onNotificationReceived(StompFrame frame) {
    try {
      final data = jsonDecode(frame.body ?? '{}');
      final type = data['type'] ?? '';

      if (type == 'new_conversation') {
        // New chat started by someone else
        _chatStore?.refreshConversations();
      }
    } catch (e) {
      print('[NOTIF] RECEIVED_ERROR: $e');
    }
  }

  // ============ HELPERS ============

  String _generateClientMessageId() {
    return '${_currentUserId}_${DateTime.now().millisecondsSinceEpoch}_${(DateTime.now().microsecond % 1000)}';
  }

  void disconnect() {
    _stompClient.deactivate();
    _isConnected = false;
  }

  // Get message status (for UI display)
  MessageStatus? getMessageStatus(String clientMessageId) {
    return _messageStates[clientMessageId]?.status;
  }
}

// ============ DATA CLASSES ============

enum MessageStatus { sending, sent, delivered, failed }

class MessageState {
  final String clientMessageId;
  MessageStatus status;
  int? serverId;
  String? error;
  final DateTime createdAt;

  MessageState({
    required this.clientMessageId,
    required this.status,
    required this.createdAt,
    this.serverId,
    this.error,
  });
}

class PendingMessage {
  final int recipientId;
  final String content;
  final String? mediaUrl;
  final String clientMessageId;
  final DateTime timestamp;

  PendingMessage({
    required this.recipientId,
    required this.content,
    this.mediaUrl,
    required this.clientMessageId,
    required this.timestamp,
  });
}
