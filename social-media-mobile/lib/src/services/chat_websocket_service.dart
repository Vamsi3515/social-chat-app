import 'package:stomp_dart_client/stomp.dart';
import 'package:stomp_dart_client/stomp_config.dart';
import 'package:stomp_dart_client/stomp_frame.dart';
import 'dart:async';
import 'dart:convert';
import '../config/api_config.dart';
import '../models/message.dart';
import '../state/chat_store.dart';

typedef OnConnectionChanged = void Function(bool isConnected);
typedef OnNotificationReceived = void Function(Map<String, dynamic> notification);

class ChatWebSocketService {
  static final ChatWebSocketService _instance = ChatWebSocketService._internal();
  
  late StompClient _stompClient;
  bool _isConnected = false;
  bool _isConnecting = false;
  Completer<void>? _connectCompleter;
  Completer<void>? _readyCompleter;
  ChatStore? _chatStore;
  final List<OnConnectionChanged> _connectionListeners = [];
  final List<OnNotificationReceived> _notificationListeners = [];
  int _currentUserId = 0;
  
  bool _notificationQueueSubscribed = false;

  factory ChatWebSocketService() {
    return _instance;
  }

  ChatWebSocketService._internal() {
    print('[WS] ChatWebSocketService INITIALIZED');
  }

  /// Inject ChatStore instance (call once at app initialization)
  void setChatStore(ChatStore store) {
    _chatStore = store;
    // Inform ChatStore of current user id if known
    try {
      print('[WS] ChatStore injected currentUser=$_currentUserId');
      if (_currentUserId != 0) {
        _chatStore?.setCurrentUserId(_currentUserId);
        print('[WS] ChatStore.setCurrentUserId=$_currentUserId');
      }
    } catch (_) {}
  }

  bool get isConnected => _isConnected;

  /// Health check: Monitor connection status
  /// Call this periodically to detect silent disconnections
  String getConnectionStatus() {
    return '''
[WS HEALTH CHECK]
  Connected: $_isConnected
  Current User: $_currentUserId
  Listeners: ${_notificationListeners.length}
  Notification Queue Subscribed: $_notificationQueueSubscribed
  ''';
  }

  Future<void> connect(String token, int userId) async {
    if (_isConnected || _isConnecting) return;
    _isConnecting = true;

    final wsUrl = ApiConfig.wsUrl;
    _currentUserId = userId;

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
          print('[WS] CONNECTING user=$_currentUserId url=$wsUrl');
        },
      ),
    );

    _stompClient.activate();

    // create a readiness completer so callers can await that subscriptions are in place
    _readyCompleter = Completer<void>();

    // Wait until onConnect completes the completer (or fail if disconnected)
    try {
      await _connectCompleter?.future;
    } catch (e) {
      // propagate
      rethrow;
    } finally {
      _connectCompleter = null;
      _isConnecting = false;
    }
  }

  void _onConnect(StompFrame frame) {
    print('[WS] ===== CONNECTED user=$_currentUserId =====');
    _isConnected = true;
    _notifyConnectionListeners(true);
    print('[WS] currentUserId=$_currentUserId');
    // Mark current user as online in ChatStore
    try {
      _chatStore?.setUserOnline(_currentUserId, true);
    } catch (_) {}
    // Inform ChatStore which user is current so it can mark reads correctly
    try {
      if (_currentUserId != 0) _chatStore?.setCurrentUserId(_currentUserId);
    } catch (_) {}
    
    // Subscribe to personal user queue for direct messages
    try {
      if (_currentUserId > 0) {
        _stompClient.subscribe(
          destination: '/user/queue/messages',
          callback: (frame) {
            _handleIncomingMessageFrame(frame);
          },
        );
        print('[WS] SUBSCRIBED /user/queue/messages');
      }
    } catch (e) {
      print('[WS] SUBSCRIBE_ERROR /user/queue/messages error=$e');
    }

    // Also subscribe to public topic as fallback
    try {
      if (_currentUserId > 0) {
        _stompClient.subscribe(
          destination: '/topic/messages.${_currentUserId}',
          callback: (frame) {
            _handleIncomingMessageFrame(frame);
          },
        );
        print('[WS] SUBSCRIBED /topic/messages.${_currentUserId}');
      }
    } catch (e) {
      print('[WS] SUBSCRIBE_ERROR /topic/messages fallback error=$e');
    }

    // Subscribe to chat topic addressed to this user id as well — some server broadcasts
    // use the recipient id as chatId. Subscribing here ensures we receive those messages.
    try {
      if (_currentUserId > 0) {
        _stompClient.subscribe(
          destination: '/topic/chat/${_currentUserId}',
          callback: (frame) {
            _handleIncomingMessageFrame(frame);
          },
        );
        print('[WS] SUBSCRIBED /topic/chat/${_currentUserId}');
      }
    } catch (e) {
      print('[WS] SUBSCRIBE_ERROR /topic/chat/${_currentUserId} error=$e');
    }

    // complete the connect completer so connect() can continue
    try {
      if (_connectCompleter != null && !_connectCompleter!.isCompleted) {
        _connectCompleter!.complete();
      }
    } catch (_) {}

    // Subscribe to presence topic once connected and update ChatStore only
    try {
      _stompClient.subscribe(
        destination: '/topic/presence',
        callback: (frame) {
          try {
            print('[PRESENCE] frame=${frame.body}');
            final data = json.decode(frame.body ?? '{}');
            if (data is Map<String, dynamic>) {
              final type = data['type'] as String? ?? '';
              final userIdDynamic = data['userId'] ?? data['user_id'] ?? data['user'];
              final userId = (userIdDynamic is int)
                  ? userIdDynamic
                  : int.tryParse(userIdDynamic?.toString() ?? '0') ?? 0;
              print('[PRESENCE] parsed type=$type userId=$userId');
              if (type == 'USER_CONNECTED') {
                _chatStore?.setUserOnline(userId, true);
              } else if (type == 'USER_DISCONNECTED') {
                _chatStore?.setUserOnline(userId, false);
              }
            }
          } catch (e, st) {
            print('[PRESENCE] UPDATE parse_error: $e\n$st');
          }
        },
      );
      print('[WS] SUBSCRIBED /topic/presence');
    } catch (e) {
      print('[WS] SUBSCRIBE_ERROR /topic/presence error=$e');
    }

    // Subscribe to calls topic on every connection (whether listeners exist now or not).
    // Uses topic-based pub/sub which is more reliable than user queues.
    try {
      if (!_notificationQueueSubscribed) {
        final callTopic = '/topic/calls.$_currentUserId';
        print('[WS] 🔄 SUBSCRIBING to $callTopic');
        _stompClient.subscribe(
          destination: callTopic,
          callback: (frame) {
            print('\n\n===== [WS] ⭐⭐⭐ STOMP CALLBACK FIRED ⭐⭐⭐ =====');
            print('[WS] 🔔 CALLBACK FIRED for $callTopic');
            print('[WS] 🔔 Frame body length=${frame.body?.length ?? 0}');
            print('[WS] 🔔 Current listeners count=${_notificationListeners.length}');
            print('[WS] 🔔 isConnected=$_isConnected');
            try {
              print('[WS] 📨 RAW WS MESSAGE: ${frame.body}');
              print('[WS] NOTIFICATION_IN raw=${frame.body}');
              final data = json.decode(frame.body ?? '{}');
              print('[WS] 📦 DECODED DATA: $data');
              print('[WS] 📦 DATA RUNTIME TYPE: ${data.runtimeType}');
              if (data is Map<String, dynamic>) {
                final type = data['type'] as String? ?? 'UNKNOWN';
                print('[WS] 📦 data type check: IS MAP | type=$type');
                print('[WS] ✅ Data is Map, calling ${_notificationListeners.length} listeners');
                if (_notificationListeners.isEmpty) {
                  print('[WS] ⚠️ ⚠️ ⚠️ NO LISTENERS REGISTERED! Message will be lost!');
                }
                for (int i = 0; i < _notificationListeners.length; i++) {
                  try {
                    print('[WS] 🔄 Calling listener[$i] of ${_notificationListeners.length}');
                    _notificationListeners[i](data);
                    print('[WS] ✅ Listener[$i] executed successfully');
                  } catch (e) {
                    print('[WS] ❌ Listener error at [$i]: $e');
                  }
                }
              } else {
                print('[WS] ❌ Data is NOT a Map, it is: ${data.runtimeType}');
              }
            } catch (e) {
              print('[WS] ❌ NOTIFICATION_PARSE_ERROR $e');
              print('[WS] ❌ Stack: ${StackTrace.current}');
            }
          },
        );
        _notificationQueueSubscribed = true;
        print('[WS] ✅ SUBSCRIBED $callTopic (on connect)');
      }
    } catch (e) {
      print('[WS] ❌ SUBSCRIBE_ERROR on connect error=$e');
    }

    // mark ready: connection established and primary subscriptions attempted
    try {
      if (_readyCompleter != null && !_readyCompleter!.isCompleted) {
        _readyCompleter!.complete();
      }
    } catch (_) {}
  }

  /// Read receipts, presence, typing and conversation state are owned by
  /// `ChatStore`. WebSocketService does not expose per-conversation streams.
  Future<void> get readyFuture async {
    if (_isConnected && (_readyCompleter == null || _readyCompleter!.isCompleted)) return;
    _readyCompleter ??= Completer<void>();
    return _readyCompleter!.future;
  }

  /// Add initial messages (e.g., loaded once via REST) into the chat stream.
  void addInitialMessages(int chatId, List<Message> messages) {
    final otherUserId = chatId;
    // Populate ChatStore only. `ChatStore` is the single source of truth.
    _chatStore?.addInitialMessages(otherUserId, messages);
  }

  /// Add an optimistic message locally to the chat stream (before server ACK).
  void addOptimisticMessage(int chatId, Message message) {
    final otherUserId = chatId;
    // Add to ChatStore only (optimistic insert). UI reads from ChatStore.
    _chatStore?.addOutgoingMessage(message, _currentUserId);
  }

  // Shared handler for incoming message frames (used by both /user and /topic subscriptions)
  void _handleIncomingMessageFrame(StompFrame frame) {
    try {
      print('[CHAT] MESSAGE_IN raw=${frame.body}');
      final data = json.decode(frame.body ?? '{}');

      // Dump top-level keys to help debug field-name mismatches
      if (data is Map<String, dynamic>) {
        print('[CHAT] MESSAGE_IN keys=${data.keys.toList()}');
      }

      // Handle typing events and control frames that may arrive on the user queue
      final type = (data is Map<String, dynamic>) ? (data['type'] as String? ?? '') : '';
      
      // Handle new conversation notifications
      if (type == 'new_conversation') {
        try {
          final userIdDynamic = data['userId'];
          final userId = (userIdDynamic is int) ? userIdDynamic : int.tryParse(userIdDynamic?.toString() ?? '0') ?? 0;
          final username = data['username'] as String? ?? 'Unknown';
          final profilePictureUrl = data['profilePictureUrl'] as String?;
          
          print('[NEW_CONV] notification from userId=$userId username=$username');
          
          // Notify all listeners about the new conversation
          for (var listener in _notificationListeners) {
            try {
              listener({
                'type': 'new_conversation',
                'userId': userId,
                'username': username,
                'profilePictureUrl': profilePictureUrl,
                'timestamp': data['timestamp'] ?? DateTime.now().toUtc().toIso8601String(),
              });
            } catch (e) {
              print('[NEW_CONV] listener error: $e');
            }
          }
          return;
        } catch (e, st) {
          print('[NEW_CONV] parse_error: $e\n$st');
          return;
        }
      }
      
      // Handle MESSAGE_READ (read receipts) frames
      if (type == 'MESSAGE_READ') {
        try {
          print('[READ] raw=${frame.body} parsedType=$type');
          final chatIdDynamic = data['chatId'];
          final readerIdDynamic = data['readerId'];
          final chatId = (chatIdDynamic is int) ? chatIdDynamic : int.tryParse(chatIdDynamic?.toString() ?? '0') ?? 0;
          final readerId = (readerIdDynamic is int) ? readerIdDynamic : int.tryParse(readerIdDynamic?.toString() ?? '0') ?? 0;
          // Determine otherUserId: if reader is current user, then I read
          // messages sent by the other person => infer senderId from chat messages
          int otherUserId = 0;
          if (readerId == _currentUserId) {
            // Try to infer senderId from existing messages in that chat
            final msgs = _chatStore?.messagesForUser(chatId) ?? [];
            int inferred = 0;
            for (var m in msgs) {
              if (m.senderId != _currentUserId) {
                inferred = m.senderId;
                break;
              }
            }
            otherUserId = inferred != 0 ? inferred : chatId;
          } else {
            otherUserId = readerId;
          }

          final idsDynamic = data['messageIds'];
          final clientIdsDynamic = data['clientMessageIds'];
          final ids = (idsDynamic is List) ? idsDynamic.map((e) => (e is int) ? e : int.tryParse(e.toString()) ?? 0).toList() : <int>[];
          final clientIds = (clientIdsDynamic is List) ? clientIdsDynamic.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList() : <String>[];

          if (ids.isNotEmpty || clientIds.isNotEmpty) {
            _chatStore?.markMessagesRead(otherUserId,
                messageIds: ids.isNotEmpty ? ids : null,
                clientMessageIds: clientIds.isNotEmpty ? clientIds : null,
                currentUserId: _currentUserId != 0 ? _currentUserId : null);
            print('[READ] applied chatId=$chatId reader=$readerId otherUser=$otherUserId ids=${ids} clientIds=${clientIds}');
          } else {
            // No ids provided: mark all unread messages for this conversation as read
            _chatStore?.markMessagesRead(otherUserId, currentUserId: _currentUserId != 0 ? _currentUserId : null);
            print('[READ] applied chatId=$chatId reader=$readerId otherUser=$otherUserId ALL');
          }
        } catch (e, st) {
          print('[READ] parse_error: $e\n$st');
        }
        return;
      }
      if (type == 'TYPING_START' || type == 'TYPING_STOP') {
        final userIdDynamic = data['userId'];
        final eventUserId = (userIdDynamic is int) ? userIdDynamic : int.tryParse(userIdDynamic?.toString() ?? '0') ?? 0;
        int recipientId = 0;
        final rec = data['receiverId'] ?? data['recipientId'] ?? data['to'] ?? data['recipient'];
        if (rec is int) recipientId = rec; else if (rec != null) recipientId = int.tryParse(rec.toString()) ?? 0;
        final routedOtherId = (eventUserId == _currentUserId && recipientId != 0) ? recipientId : eventUserId;

        final isTyping = (type == 'TYPING_START');
        if (eventUserId == _currentUserId) {
          print('[TYPING] ignored_self userId=$eventUserId');
          return;
        }
        print('[TYPING] UPDATE routedChat otherUser=$routedOtherId user=$eventUserId isTyping=$isTyping');
        _chatStore?.setTyping(routedOtherId, isTyping);
        return;
      }

      // Otherwise treat as a message-like frame
      final msgData = data as Map<String, dynamic>;
      // Print important message-like fields that often differ between servers
      print('[CHAT] MESSAGE_IN_FIELDS idField=${msgData['id'] ?? msgData['messageId'] ?? msgData['message_id']} clientField=${msgData['clientMessageId'] ?? msgData['messageId'] ?? msgData['message_id'] ?? msgData['messageId']} readAt=${msgData['readAt'] ?? msgData['read_at']} sender=${msgData['senderId'] ?? msgData['sender_id']} recipient=${msgData['recipientId'] ?? msgData['receiverId'] ?? msgData['receiver_id']}');
      var message = Message.fromJson(msgData);
      // If server explicitly sent a MESSAGE_RECEIVED control frame, treat
      // this as the server ACK for delivery and move status to `sent` so
      // UI transitions from ⏰ -> ✓ correctly even when no numeric id is present.
      if (type == 'MESSAGE_RECEIVED') {
        message = message.copyWith(status: MessageStatus.sent);
      }
      print('[CHAT] MESSAGE_PARSED id=${message.id} clientId=${message.clientMessageId} from=${message.senderId} to=${message.recipientId} readAt=${message.readAt} status=${message.status}');

      final otherId = (message.senderId == _currentUserId) ? message.recipientId : message.senderId;

      // Update ChatStore only; do not retain any per-screen listeners or pending queues.
      _chatStore?.addIncomingMessage(message, _currentUserId);

      // If the conversation is currently open in the UI and this message is
      // addressed to the current user, mark this specific message as read
      // immediately and notify the server — but only if the message arrived
      // after the conversation became active. This prevents messages that
      // arrived while the chat was closed from being auto-marked.
      try {
        if (_chatStore != null && _currentUserId != 0 && _chatStore!.activeChatUserId == otherId && message.recipientId == _currentUserId) {
          final activeSince = _chatStore!.activeSinceFor(otherId);
          final msgTime = message.createdAt.toUtc();
          final shouldAutoMark = (activeSince != null) ? !msgTime.isBefore(activeSince) : false;
          print('[READ] auto-mark check chat=$otherId activeSince=$activeSince msgTime=$msgTime shouldAutoMark=$shouldAutoMark');
          if (shouldAutoMark) {
            // Prefer server id if present, otherwise use clientMessageId
            if (message.id != 0) {
              _chatStore!.markMessagesRead(otherId, messageIds: [message.id], currentUserId: _currentUserId);
              // Best-effort notify server; do not await
              sendMessageRead(otherId, messageIds: [message.id]);
              print('[READ] auto-marked id=${message.id} chat=$otherId');
            } else if (message.clientMessageId != null && message.clientMessageId!.isNotEmpty) {
              _chatStore!.markMessagesRead(otherId, clientMessageIds: [message.clientMessageId!], currentUserId: _currentUserId);
              sendMessageRead(otherId, clientMessageIds: [message.clientMessageId!]);
              print('[READ] auto-marked cid=${message.clientMessageId} chat=$otherId');
            }
          } else {
            print('[READ] skipped auto-mark chat=$otherId msgTime=$msgTime activeSince=$activeSince');
          }
        }
      } catch (e, st) {
        print('[READ] auto-mark error: $e\n$st');
      }

      // No legacy listener handling: ChatStore owns message delivery.
    } catch (e, st) {
      print('[CHAT] MESSAGE_IN parse_error: $e\n$st');
    }
  }

  void _onDisconnect(StompFrame frame) {
    print('\n\n===== [WS] ❌❌❌ DISCONNECTED ❌❌❌ =====');
    print('[WS] DISCONNECTED - this may cause missed notifications!');
    _isConnected = false;
    _notifyConnectionListeners(false);
    // Mark current user offline in ChatStore
    try {
      if (_currentUserId != 0) _chatStore?.setUserOnline(_currentUserId, false);
    } catch (_) {}
  }

  void _onStompError(StompFrame frame) {
    print('\n\n===== [WS] ⚠️⚠️⚠️ STOMP ERROR ⚠️⚠️⚠️ =====');
    print('[WS] STOMP_ERROR ${frame.body}');
  }

  void _onWebSocketError(dynamic error) {
    print('\n\n===== [WS] ❌ WEBSOCKET ERROR ❌ =====');
    print('[WS] ERROR $error');
    _isConnected = false;
    _notifyConnectionListeners(false);
    // Mark current user offline on websocket error
    try {
      if (_currentUserId != 0) _chatStore?.setUserOnline(_currentUserId, false);
    } catch (_) {}
  }

  // Per-conversation subscribe APIs removed. UI must read from ChatStore.

  /// Subscribe to realtime notifications for the current user.
  /// Each listener is added only once - duplicates are prevented.
  void subscribeToNotifications(OnNotificationReceived listener) {
    print('[WS] 🔔 subscribeToNotifications CALLED');
    print('[WS] 🔔 listener=$listener');
    print('[WS] 🔔 listeners count BEFORE add=${_notificationListeners.length}');
    
    // Prevent duplicate listeners by checking if this exact listener is already registered
    if (!_notificationListeners.contains(listener)) {
      _notificationListeners.add(listener);
      print('[WS] ✅ Listener added (new)');
    } else {
      print('[WS] ⚠️ Listener already registered, skipping duplicate');
    }
    
    print('[WS] 🔔 listeners count AFTER add=${_notificationListeners.length}');
    print('[WS] 🔔 isConnected=$_isConnected _notificationQueueSubscribed=$_notificationQueueSubscribed');
    print('[WS] ℹ️ STOMP subscription happens in _onConnect() only. This just adds listener.');
  }

  void unsubscribeFromNotifications(OnNotificationReceived listener) {
    print('[WS] 🗑️ unsubscribeFromNotifications CALLED');
    _notificationListeners.remove(listener);
    print('[WS] 🗑️ listeners count after remove=${_notificationListeners.length}');
  }

  // Per-conversation unsubscribe/query APIs removed.

  /// Send a message via WebSocket
  Future<void> sendMessage(int recipientId, String content, {String? mediaUrl}) async {
    // Do not block sending solely based on global connection status; allow higher-level
    // logic to gate sends by per-conversation subscription readiness.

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
      print('[CHAT] MESSAGE_OUT to=$recipientId');
    } catch (e) {
      print('[CHAT] MESSAGE_OUT_ERROR to=$recipientId error=$e');
      rethrow;
    }
  }

  /// Send a chat message using MESSAGE_SEND contract. `chatId` is the chat identifier
  /// (for 1:1 we use the other user's id as chatId). `clientMessageId` is a client-generated
  /// string used to correlate optimistic messages with server MESSAGE_RECEIVED.
  Future<void> sendChatMessage(int chatId, int recipientId, String content, String clientMessageId, DateTime timestamp) async {
    // Always attempt to send MESSAGE_SEND. Do not gate on any boolean flags.
    try {
      final payload = {
        'type': 'MESSAGE_SEND',
        'chatId': chatId,
        'senderId': _currentUserId,
        'receiverId': recipientId,
        'content': content,
        'messageId': clientMessageId,
        'timestamp': timestamp.toUtc().toIso8601String(),
      };
      _stompClient.send(
        destination: '/app/message.send',
        body: json.encode(payload),
      );
      print('[CHAT] MESSAGE_OUT type=MESSAGE_SEND chatId=$chatId messageId=$clientMessageId');
    } catch (e) {
      print('[CHAT] MESSAGE_OUT_ERROR type=MESSAGE_SEND chatId=$chatId error=$e');
      // Do not throw; allow caller/UI to continue. Optionally UI may show error.
    }
  }

  /// Send MESSAGE_READ for messages that became visible to the receiver.
  Future<void> sendMessageRead(int chatId, {List<int>? messageIds, List<String>? clientMessageIds}) async {
    if (!_isConnected) {
      // Best-effort: if not connected, drop silently (server will be updated via REST fallback elsewhere).
      print('[CHAT] MESSAGE_OUT blocked NOT_CONNECTED type=MESSAGE_READ chatId=$chatId');
      return;
    }

    try {
      final payload = <String, dynamic>{
        'type': 'MESSAGE_READ',
        'chatId': chatId,
        'readerId': _currentUserId,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      };
      if (messageIds != null && messageIds.isNotEmpty) payload['messageIds'] = messageIds;
      if (clientMessageIds != null && clientMessageIds.isNotEmpty) payload['clientMessageIds'] = clientMessageIds;

      _stompClient.send(
        destination: '/app/message.read',
        body: json.encode(payload),
      );
      print('[CHAT] MESSAGE_OUT type=MESSAGE_READ chatId=$chatId ids=${messageIds ?? []} clientIds=${clientMessageIds ?? []}');
    } catch (e) {
      print('[CHAT] MESSAGE_OUT_ERROR type=MESSAGE_READ chatId=$chatId error=$e');
    }
  }

  /// Send typing indicator to another user
  Future<void> sendTyping(int recipientId, bool isTyping) async {
    if (!_isConnected) {
      print('[TYPING] UPDATE OUT blocked NOT_CONNECTED receiver=$recipientId isTyping=$isTyping');
      return;
    }

    try {
      _stompClient.send(
        destination: '/app/chat.typing',
        body: json.encode({
          'receiverId': recipientId,
          'isTyping': isTyping,
        }),
      );
      print('[TYPING] UPDATE OUT receiver=$recipientId isTyping=$isTyping');
    } catch (e) {
      print('[TYPING] UPDATE_ERROR receiver=$recipientId error=$e');
    }
  }

  /// Send TYPING_START for a chatId following contract (no persistence).
  Future<void> sendTypingStart(int chatId) async {
    if (!_isConnected) {
      print('[TYPING] UPDATE OUT blocked NOT_CONNECTED START chatId=$chatId');
      return;
    }
    try {
      final payload = {
        'type': 'TYPING_START',
        'chatId': chatId,
        'userId': _currentUserId,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      };
      _stompClient.send(
        destination: '/app/typing.start',
        body: json.encode(payload),
      );
      print('[TYPING] UPDATE OUT START chatId=$chatId user=$_currentUserId');
    } catch (e) {
      print('[TYPING] UPDATE_ERROR START chatId=$chatId error=$e');
    }
  }

  /// Send TYPING_STOP for a chatId following contract (no persistence).
  Future<void> sendTypingStop(int chatId) async {
    if (!_isConnected) {
      print('[TYPING] UPDATE OUT blocked NOT_CONNECTED STOP chatId=$chatId');
      return;
    }
    try {
      final payload = {
        'type': 'TYPING_STOP',
        'chatId': chatId,
        'userId': _currentUserId,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      };
      _stompClient.send(
        destination: '/app/typing.stop',
        body: json.encode(payload),
      );
      print('[TYPING] UPDATE OUT STOP chatId=$chatId user=$_currentUserId');
    } catch (e) {
      print('[TYPING] UPDATE_ERROR STOP chatId=$chatId error=$e');
    }
  }

  /// Send call signaling event through STOMP.
  /// `type` should be one of CALL_INVITE, CALL_ACCEPT, CALL_REJECT, CALL_END
  Future<void> sendCallSignal(String type, Map<String, dynamic> payload) async {
    print('[WS] 📤 sendCallSignal CALLED type=$type');
    print('[WS] 📤 payload=$payload');
    print('[WS] 📤 _isConnected=$_isConnected');
    if (!_isConnected) {
      print('[WS] ❌ CALL_OUT blocked NOT_CONNECTED type=$type');
      return;
    }
    try {
      final body = <String, dynamic>{'type': type, 'payload': payload};
      print('[WS] 📤 sending to /app/call.signal body=$body');
      _stompClient.send(
        destination: '/app/call.signal',
        body: json.encode(body),
      );
      print('[WS] ✅ CALL_OUT sent type=$type');
    } catch (e) {
      print('[WS] ❌ CALL_OUT_ERROR type=$type error=$e');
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
    _notificationQueueSubscribed = false;
    // Ensure current user marked offline in ChatStore
    try {
      if (_currentUserId != 0) _chatStore?.setUserOnline(_currentUserId, false);
    } catch (_) {}
    // DO NOT CLEAR _notificationListeners!
    // Listeners should persist across disconnections so they re-register on reconnect
    print('[WS] 🔔 NOT clearing listeners on disconnect (count=${_notificationListeners.length})');
  }

  /// Reconnect to WebSocket
  Future<void> reconnect(String token, int userId) async {
    await disconnect();
    await Future.delayed(const Duration(seconds: 1));
    await connect(token, userId);
  }
}
