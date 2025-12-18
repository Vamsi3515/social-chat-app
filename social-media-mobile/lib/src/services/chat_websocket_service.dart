import 'package:stomp_dart_client/stomp.dart';
import 'package:stomp_dart_client/stomp_config.dart';
import 'package:stomp_dart_client/stomp_frame.dart';
import 'dart:convert';
import '../models/message.dart';

typedef OnMessageReceived = void Function(Message message);
typedef OnConnectionChanged = void Function(bool isConnected);
typedef OnNotificationReceived = void Function(Map<String, dynamic> notification);

class ChatWebSocketService {
  static final ChatWebSocketService _instance = ChatWebSocketService._internal();
  
  late StompClient _stompClient;
  bool _isConnected = false;
  final Map<int, List<OnMessageReceived>> _messageListeners = {};
  final List<OnConnectionChanged> _connectionListeners = [];
  final List<OnNotificationReceived> _notificationListeners = [];
  int _currentUserId = 0;
  bool _userQueueSubscribed = false;
  bool _notificationQueueSubscribed = false;

  factory ChatWebSocketService() {
    return _instance;
  }

  ChatWebSocketService._internal();

  bool get isConnected => _isConnected;

  Future<void> connect(String token, int userId) async {
    if (_isConnected) return;

    final wsUrl = 'http://192.168.31.74:8082/ws';
    _currentUserId = userId;
    _userQueueSubscribed = false;
    
    _stompClient = StompClient(
      config: StompConfig.SockJS(
        url: wsUrl,
        onConnect: _onConnect,
        onDisconnect: _onDisconnect,
        onStompError: _onStompError,
        onWebSocketError: _onWebSocketError,
        beforeConnect: () async {
          print('[WebSocket] Attempting connection...');
        },
      ),
    );

    _stompClient.activate();
  }

  void _onConnect(StompFrame frame) {
    print('[WebSocket] Connected successfully');
    _isConnected = true;
    _notifyConnectionListeners(true);
  }

  void _onDisconnect(StompFrame frame) {
    print('[WebSocket] Disconnected');
    _isConnected = false;
    _notifyConnectionListeners(false);
  }

  void _onStompError(StompFrame frame) {
    print('[WebSocket] STOMP Error: ${frame.body}');
  }

  void _onWebSocketError(dynamic error) {
    print('[WebSocket] WebSocket Error: $error');
    _isConnected = false;
    _notifyConnectionListeners(false);
  }

  /// Subscribe to messages for a specific conversation
  void subscribeToConversation(
    int otherUserId,
    OnMessageReceived onMessageReceived,
  ) {
    if (!_isConnected) {
      print('[WebSocket] Not connected, cannot subscribe');
      return;
    }

    // Add listener
    if (!_messageListeners.containsKey(otherUserId)) {
      _messageListeners[otherUserId] = [];
    }
    _messageListeners[otherUserId]!.add(onMessageReceived);

    // Subscribe once to the user message queue and fan-out to the right conversation listeners.
    if (!_userQueueSubscribed) {
      _stompClient.subscribe(
        destination: '/user/queue/messages',
        callback: (frame) {
          try {
            final msgData = json.decode(frame.body ?? '{}');
            final message = Message.fromJson(msgData);

            // Determine the other participant of this message relative to current user
            final otherId = (message.senderId == _currentUserId)
                ? message.recipientId
                : message.senderId;

            final listeners = _messageListeners[otherId];
            if (listeners != null) {
              for (var listener in listeners) {
                listener(message);
              }
            }
          } catch (e) {
            print('[WebSocket] Error parsing message: $e');
          }
        },
      );
      _userQueueSubscribed = true;
      print('[WebSocket] Subscribed to /user/queue/messages');
    }

    print('[WebSocket] Added listener for conversation with user $otherUserId');
  }

  /// Subscribe to realtime notifications for the current user.
  void subscribeToNotifications(OnNotificationReceived listener) {
    if (!_isConnected) {
      print('[WebSocket] Not connected, cannot subscribe to notifications');
      return;
    }

    _notificationListeners.add(listener);

    if (!_notificationQueueSubscribed) {
      _stompClient.subscribe(
        destination: '/user/queue/notifications',
        callback: (frame) {
          try {
            final data = json.decode(frame.body ?? '{}');
            if (data is Map<String, dynamic>) {
              for (var l in _notificationListeners) {
                l(data);
              }
            }
          } catch (e) {
            print('[WebSocket] Error parsing notification: $e');
          }
        },
      );
      _notificationQueueSubscribed = true;
      print('[WebSocket] Subscribed to /user/queue/notifications');
    }
  }

  void unsubscribeFromNotifications(OnNotificationReceived listener) {
    _notificationListeners.remove(listener);
  }

  /// Unsubscribe from messages for a specific conversation
  void unsubscribeFromConversation(int otherUserId) {
    if (_messageListeners.containsKey(otherUserId)) {
      _messageListeners.remove(otherUserId);
    }
  }

  /// Send a message via WebSocket
  Future<void> sendMessage(int recipientId, String content, {String? mediaUrl}) async {
    if (!_isConnected) {
      print('[WebSocket] Not connected, cannot send message');
      throw Exception('WebSocket not connected');
    }

    // Prevent sending messages to self
    if (_currentUserId != 0 && recipientId == _currentUserId) {
      throw Exception('You cannot send messages to yourself');
    }

    try {
      _stompClient.send(
        destination: '/app/chat.send',
        body: json.encode({
          // Backend expects `receiverId`
          'receiverId': recipientId,
          'content': content,
          if (mediaUrl != null) 'mediaUrl': mediaUrl,
        }),
      );
      print('[WebSocket] Message sent to user $recipientId');
    } catch (e) {
      print('[WebSocket] Error sending message: $e');
      rethrow;
    }
  }

  /// Add listener for connection status changes
  void addConnectionListener(OnConnectionChanged listener) {
    _connectionListeners.add(listener);
  }

  /// Remove connection listener
  void removeConnectionListener(OnConnectionChanged listener) {
    _connectionListeners.remove(listener);
  }

  void _notifyConnectionListeners(bool isConnected) {
    for (var listener in _connectionListeners) {
      listener(isConnected);
    }
  }

  /// Disconnect from WebSocket
  Future<void> disconnect() async {
    if (_isConnected) {
      _stompClient.deactivate();
      _isConnected = false;
      _notifyConnectionListeners(false);
    }
    _userQueueSubscribed = false;
    _notificationQueueSubscribed = false;
    _messageListeners.clear();
    _notificationListeners.clear();
  }

  /// Reconnect to WebSocket
  Future<void> reconnect(String token, int userId) async {
    await disconnect();
    await Future.delayed(const Duration(seconds: 1));
    await connect(token, userId);
  }
}
