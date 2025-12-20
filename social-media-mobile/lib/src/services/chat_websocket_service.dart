import 'package:stomp_dart_client/stomp.dart';
import 'package:stomp_dart_client/stomp_config.dart';
import 'package:stomp_dart_client/stomp_frame.dart';
import 'dart:async';
import 'dart:convert';
import '../config/api_config.dart';
import '../models/message.dart';

typedef OnMessageReceived = void Function(Message message);
typedef OnConnectionChanged = void Function(bool isConnected);
typedef OnNotificationReceived = void Function(Map<String, dynamic> notification);

class ChatWebSocketService {
  static final ChatWebSocketService _instance = ChatWebSocketService._internal();
  
  late StompClient _stompClient;
  bool _isConnected = false;
  Completer<void>? _connectCompleter;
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

    final wsUrl = ApiConfig.wsUrl;
    _currentUserId = userId;
    _userQueueSubscribed = false;

    // Prepare a completer so callers can await until the STOMP client is fully connected
    _connectCompleter = Completer<void>();

    final connectHeaders = {
      'Authorization': 'Bearer $token',
    };

    _stompClient = StompClient(
      config: StompConfig.SockJS(
        url: wsUrl,
        // Pass token in websocket/STOMP connect headers so server can authenticate principal
        webSocketConnectHeaders: connectHeaders,
        stompConnectHeaders: connectHeaders,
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

    // Wait until onConnect completes the completer (or fail if disconnected)
    try {
      await _connectCompleter?.future;
    } catch (e) {
      // propagate
      rethrow;
    } finally {
      _connectCompleter = null;
    }
  }

  void _onConnect(StompFrame frame) {
    print('[WebSocket] Connected successfully');
    _isConnected = true;
    _notifyConnectionListeners(true);
    print('[WebSocket] currentUserId=$_currentUserId');
    // Subscribe to a public per-user topic as a fallback (server should also send to /user/queue/messages)
    try {
      if (_currentUserId > 0) {
        _stompClient.subscribe(
          destination: '/topic/messages.${_currentUserId}',
          callback: (frame) {
            _handleIncomingMessageFrame(frame);
          },
        );
        print('[WebSocket] Subscribed to /topic/messages.${_currentUserId}');
      }
    } catch (e) {
      print('[WebSocket] Error subscribing to topic fallback: $e');
    }

    // complete the connect completer so connect() can continue
    try {
      if (_connectCompleter != null && !_connectCompleter!.isCompleted) {
        _connectCompleter!.complete();
      }
    } catch (_) {}
  }

  // Shared handler for incoming message frames (used by both /user and /topic subscriptions)
  void _handleIncomingMessageFrame(StompFrame frame) {
    try {
      print('[WebSocket] frame received: ${frame.body}');
      final msgData = json.decode(frame.body ?? '{}');
      final message = Message.fromJson(msgData);
      print('[WebSocket] parsed message id=${message.id} from=${message.senderId} to=${message.recipientId}');

      final otherId = (message.senderId == _currentUserId) ? message.recipientId : message.senderId;
      final listeners = _messageListeners[otherId];
      if (listeners != null) {
        print('[WebSocket] dispatching message id=${message.id} to ${listeners.length} listeners for otherId=$otherId');
        for (var listener in listeners) {
          try {
            listener(message);
          } catch (e) {
            print('[WebSocket] listener error: $e');
          }
        }
      } else {
        print('[WebSocket] no listeners for otherId=$otherId; storing to pending');
        // If needed, could store pending messages for when user opens chat
      }
    } catch (e, st) {
      print('[WebSocket] Error parsing message: $e\n$st');
    }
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
            print('[WebSocket] frame received on /user/queue/messages: ${frame.body}');
            final msgData = json.decode(frame.body ?? '{}');
            final message = Message.fromJson(msgData);
            print('[WebSocket] parsed message id=${message.id} from=${message.senderId} to=${message.recipientId}');

            // Determine the other participant of this message relative to current user
            final otherId = (message.senderId == _currentUserId)
                ? message.recipientId
                : message.senderId;

            final listeners = _messageListeners[otherId];
            if (listeners != null) {
              print('[WebSocket] dispatching message id=${message.id} to ${listeners.length} listeners for otherId=$otherId');
              for (var listener in listeners) {
                try {
                  listener(message);
                } catch (e) {
                  print('[WebSocket] listener error: $e');
                }
              }
            } else {
              print('[WebSocket] no listeners for otherId=$otherId');
            }
          } catch (e, st) {
            print('[WebSocket] Error parsing message: $e\n$st');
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
