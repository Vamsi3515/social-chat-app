import 'package:stomp_dart_client/stomp.dart';
import 'package:stomp_dart_client/stomp_config.dart';
import 'package:stomp_dart_client/stomp_frame.dart';
import 'dart:async';
import 'dart:convert';
import '../config/api_config.dart';
import '../models/message.dart';
import '../state/chat_store.dart';

typedef OnMessageReceived = void Function(Message message);
typedef OnConnectionChanged = void Function(bool isConnected);
typedef OnNotificationReceived = void Function(Map<String, dynamic> notification);

class ChatWebSocketService {
  static final ChatWebSocketService _instance = ChatWebSocketService._internal();
  
  late StompClient _stompClient;
  bool _isConnected = false;
  Completer<void>? _connectCompleter;
  Completer<void>? _readyCompleter;
  ChatStore? _chatStore;
  final Map<int, List<OnMessageReceived>> _messageListeners = {};
  final Map<int, List<Message>> _pendingMessages = {};
  // Controllers keyed by otherUserId (the other participant in a 1:1 chat).
  final Map<int, StreamController<Message>> _conversationControllers = {};
  final Map<int, StreamController<bool>> _typingControllers = {};
  // Maintain in-memory message buffers per otherUserId and a stream of the whole list
  final Map<int, List<Message>> _conversationBuffers = {};
  final Map<int, StreamController<List<Message>>> _conversationListControllers = {};
  final Set<int> _activeConversationSubscriptions = {};
  final Map<int, bool> _subscriptionReady = {};
  final Map<int, bool> _presence = {};
  final StreamController<Map<int, bool>> _presenceController = StreamController<Map<int, bool>>.broadcast();
  final List<OnConnectionChanged> _connectionListeners = [];
  final List<OnNotificationReceived> _notificationListeners = [];
  int _currentUserId = 0;
  bool _userQueueSubscribed = false;
  bool _notificationQueueSubscribed = false;

  factory ChatWebSocketService() {
    return _instance;
  }

  ChatWebSocketService._internal();

  /// Inject ChatStore instance (call once at app initialization)
  void setChatStore(ChatStore store) {
    _chatStore = store;
  }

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
    }
  }

  void _onConnect(StompFrame frame) {
    print('[WS] CONNECTED user=$_currentUserId');
    _isConnected = true;
    _notifyConnectionListeners(true);
    print('[WS] currentUserId=$_currentUserId');
    // Mark current user as online in ChatStore
    try {
      _presence[_currentUserId] = true;
      _chatStore?.setUserOnline(_currentUserId, true);
      _presenceController.add(Map<int, bool>.from(_presence));
      print('[PRESENCE] userId=${_currentUserId} ONLINE');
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

    // Subscribe to presence topic once connected
    try {
      _stompClient.subscribe(
        destination: '/topic/presence',
        callback: (frame) {
          try {
            final data = json.decode(frame.body ?? '{}');
            if (data is Map<String, dynamic>) {
              final type = data['type'] as String? ?? '';
              final userIdDynamic = data['userId'];
              final userId = (userIdDynamic is int)
                  ? userIdDynamic
                  : int.tryParse(userIdDynamic?.toString() ?? '0') ?? 0;
                if (type == 'USER_CONNECTED') {
                  _presence[userId] = true;
                  _chatStore?.setUserOnline(userId, true);
                  _presenceController.add(Map<int, bool>.from(_presence));
                  print('[PRESENCE] userId=$userId ONLINE');
                } else if (type == 'USER_DISCONNECTED') {
                  _presence[userId] = false;
                  _chatStore?.setUserOnline(userId, false);
                  _presenceController.add(Map<int, bool>.from(_presence));
                  print('[PRESENCE] userId=$userId OFFLINE');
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

    // mark ready: connection established and primary subscriptions attempted
    try {
      if (_readyCompleter != null && !_readyCompleter!.isCompleted) {
        _readyCompleter!.complete();
      }
    } catch (_) {}
  }

  /// Returns a stream of presence updates. The stream immediately emits the
  /// current presence snapshot (so subscribers do not have to wait for the
  /// next presence event) and then yields subsequent updates.
  Stream<Map<int, bool>> presenceStream() async* {
    yield Map<int, bool>.from(_presence);
    yield* _presenceController.stream;
  }

  /// Synchronously return the current presence snapshot.
  Map<int, bool> getPresenceSnapshot() {
    return Map<int, bool>.from(_presence);
  }

  /// Future that completes when the STOMP connection is established and primary
  /// subscriptions (user/presence) have been initiated. Useful for app-root
  /// initialization to ensure readiness before screens subscribe.
  Future<void> get readyFuture async {
    if (_isConnected && (_readyCompleter == null || _readyCompleter!.isCompleted)) return;
    _readyCompleter ??= Completer<void>();
    return _readyCompleter!.future;
  }

  /// Returns a broadcast stream for a specific chatId. Creates subscription to
  /// `/topic/chat/{chatId}` on first access.
  Stream<Message> chatStream(int chatId) {
    // chatId here is the other user's id (otherUserId) for 1:1 chats.
    final otherUserId = chatId;
    if (!_conversationControllers.containsKey(otherUserId)) {
      final controller = StreamController<Message>.broadcast();
      _conversationControllers[otherUserId] = controller;

      // Ensure STOMP subscription to server topic for this chat id (destination may vary server-side)
      try {
        _stompClient.subscribe(
          destination: '/topic/chat/$otherUserId',
          callback: (frame) {
            try {
              final data = json.decode(frame.body ?? '{}');
              if (data is Map<String, dynamic>) {
                final type = data['type'] as String? ?? '';

                if (type == 'TYPING_START' || type == 'TYPING_STOP') {
                  // typing event contains `userId` (sender). Determine otherUserId using sender/receiver semantics.
                  final userIdDynamic = data['userId'];
                  final eventUserId = (userIdDynamic is int)
                      ? userIdDynamic
                      : int.tryParse(userIdDynamic?.toString() ?? '0') ?? 0;

                  // Try to extract recipientId if present in payload using common keys
                  int recipientId = 0;
                  final rec = data['receiverId'] ?? data['recipientId'] ?? data['to'] ?? data['recipient'];
                  if (rec is int) recipientId = rec;
                  else if (rec != null) recipientId = int.tryParse(rec.toString()) ?? 0;

                  // Compute otherUserId for routing
                  final routedOtherId = (eventUserId == _currentUserId && recipientId != 0) ? recipientId : eventUserId;

                  // Ensure typing controller exists for routed other user
                  if (!_typingControllers.containsKey(routedOtherId)) {
                    _typingControllers[routedOtherId] = StreamController<bool>.broadcast();
                  }

                  final isTyping = (type == 'TYPING_START');
                  if (eventUserId == _currentUserId) {
                    print('[TYPING] ignored_self userId=$eventUserId');
                    return; // do not add echo to UI typing
                  }
                  print('[TYPING] UPDATE routedChat otherUser=$routedOtherId user=$eventUserId isTyping=$isTyping');
                  _typingControllers[routedOtherId]!.add(isTyping);
                  return; // do not treat as message
                }

                // Otherwise assume it's a message; parse and route by otherUserId
                final msg = Message.fromJson(data as Map<String, dynamic>);
                final routedOtherId = (msg.senderId == _currentUserId) ? msg.recipientId : msg.senderId;

                // add to the conversation controller for the routed other user
                final convController = _conversationControllers[routedOtherId];
                if (convController != null && !convController.isClosed) {
                  convController.add(msg);
                } else {
                  // If no controller exists for routed other user, create one and add
                  final c = StreamController<Message>.broadcast();
                  _conversationControllers[routedOtherId] = c;
                  c.add(msg);
                }

                // Update ChatStore with incoming message
                _chatStore?.addIncomingMessage(msg, _currentUserId);

                // Update the buffered conversation list and emit to list subscribers
                final buf = _conversationBuffers.putIfAbsent(routedOtherId, () => <Message>[]);
                // avoid duplicates by clientMessageId or id
                final exists = buf.any((m) => (m.clientMessageId != null && m.clientMessageId == msg.clientMessageId) || (m.id != 0 && m.id == msg.id));
                if (!exists) {
                  buf.add(msg);
                  // ensure list controller exists and emit snapshot
                  final listCtrl = _conversationListControllers.putIfAbsent(routedOtherId, () => StreamController<List<Message>>.broadcast());
                  try {
                    listCtrl.add(List<Message>.from(buf));
                  } catch (_) {}
                }
              }
            } catch (e, st) {
              print('[CHAT] MESSAGE_IN parse_error dest=$otherUserId: $e\n$st');
            }
          },
        );

        // mark this chat subscription as ready so UI can enable sending to the other user
        _subscriptionReady[otherUserId] = true;
        _activeConversationSubscriptions.add(otherUserId);
        print('[WS] SUBSCRIBED /topic/chat/$otherUserId');
        print('[WS] CHAT_SUBSCRIBED otherUser=$otherUserId');
      } catch (e) {
        print('[WS] SUBSCRIBE_ERROR /topic/chat/$otherUserId error=$e');
      }
    }
    return _conversationControllers[otherUserId]!.stream;
  }

  /// Returns a stream of the entire message list for a conversation (otherUserId).
  /// The stream emits the current buffered list immediately and subsequent updates.
  Stream<List<Message>> messagesForUser(int otherUserId) {
    final buf = _conversationBuffers.putIfAbsent(otherUserId, () => <Message>[]);
    final ctrl = _conversationListControllers.putIfAbsent(otherUserId, () => StreamController<List<Message>>.broadcast());
    // emit current snapshot asynchronously
    Future.microtask(() => ctrl.add(List<Message>.from(buf)));
    return ctrl.stream;
  }

  /// Return a copy of the buffered conversation messages for `otherUserId`.
  List<Message> getConversationSnapshot(int otherUserId) {
    final buf = _conversationBuffers[otherUserId];
    return buf != null ? List<Message>.from(buf) : <Message>[];
  }

  /// Apply read receipts to the buffered conversation list and emit updated snapshots.
  void applyReadReceipts(int otherUserId, {List<int>? messageIds, List<String>? clientMessageIds}) {
    final buf = _conversationBuffers[otherUserId];
    if (buf == null || buf.isEmpty) return;
    var changed = false;
    if (messageIds != null && messageIds.isNotEmpty) {
      for (var id in messageIds) {
        final idx = buf.indexWhere((m) => m.id == id);
        if (idx >= 0 && !buf[idx].isRead) {
          final m = buf[idx];
          buf[idx] = m.copyWith(isRead: true);
          changed = true;
        }
      }
    }
    if (clientMessageIds != null && clientMessageIds.isNotEmpty) {
      for (var cid in clientMessageIds) {
        final idx = buf.indexWhere((m) => m.clientMessageId == cid);
        if (idx >= 0 && !buf[idx].isRead) {
          final m = buf[idx];
          buf[idx] = m.copyWith(isRead: true);
          changed = true;
        }
      }
    }
    if (changed) {
      final listCtrl = _conversationListControllers.putIfAbsent(otherUserId, () => StreamController<List<Message>>.broadcast());
      try {
        listCtrl.add(List<Message>.from(buf));
      } catch (_) {}
    }
  }

  /// Stream of typing events (true == typing, false == stopped) for a chatId
  Stream<bool> typingStream(int chatId) {
    final otherUserId = chatId;
    if (!_typingControllers.containsKey(otherUserId)) {
      _typingControllers[otherUserId] = StreamController<bool>.broadcast();
    }
    return _typingControllers[otherUserId]!.stream;
  }

  /// Add initial messages (e.g., loaded once via REST) into the chat stream.
  void addInitialMessages(int chatId, List<Message> messages) {
    final otherUserId = chatId;
    // populate ChatStore
    _chatStore?.addInitialMessages(otherUserId, messages);

    // populate buffer and emit list snapshot
    final buf = _conversationBuffers.putIfAbsent(otherUserId, () => <Message>[]);
    for (var m in messages) {
      final exists = buf.any((x) => (x.clientMessageId != null && x.clientMessageId == m.clientMessageId) || (x.id != 0 && x.id == m.id));
      if (!exists) buf.add(m);
    }
    final listCtrl = _conversationListControllers.putIfAbsent(otherUserId, () => StreamController<List<Message>>.broadcast());
    listCtrl.add(List<Message>.from(buf));

    // also forward individual messages to per-message stream controllers for compatibility
    final controller = _conversationControllers[otherUserId] ??= StreamController<Message>.broadcast();
    for (var m in messages) controller.add(m);
  }

  /// Add an optimistic message locally to the chat stream (before server ACK).
  void addOptimisticMessage(int chatId, Message message) {
    final otherUserId = chatId;
    // add to ChatStore
    _chatStore?.addOutgoingMessage(message, _currentUserId);

    // add to per-message stream
    final controller = _conversationControllers[otherUserId];
    if (controller != null && !controller.isClosed) {
      controller.add(message);
    }
    // add to buffer and emit updated list
    final buf = _conversationBuffers.putIfAbsent(otherUserId, () => <Message>[]);
    final exists = buf.any((m) => (m.clientMessageId != null && m.clientMessageId == message.clientMessageId) || (m.id != 0 && m.id == message.id));
    if (!exists) {
      buf.add(message);
      final listCtrl = _conversationListControllers.putIfAbsent(otherUserId, () => StreamController<List<Message>>.broadcast());
      try {
        listCtrl.add(List<Message>.from(buf));
      } catch (_) {}
    }
  }

  // Shared handler for incoming message frames (used by both /user and /topic subscriptions)
  void _handleIncomingMessageFrame(StompFrame frame) {
    try {
      print('[CHAT] MESSAGE_IN frame=${frame.body}');
      final data = json.decode(frame.body ?? '{}');

      // Handle typing events that may arrive on the user queue
      final type = (data is Map<String, dynamic>) ? (data['type'] as String? ?? '') : '';
      if (type == 'TYPING_START' || type == 'TYPING_STOP') {
        final userIdDynamic = data['userId'];
        final eventUserId = (userIdDynamic is int) ? userIdDynamic : int.tryParse(userIdDynamic?.toString() ?? '0') ?? 0;
        int recipientId = 0;
        final rec = data['receiverId'] ?? data['recipientId'] ?? data['to'] ?? data['recipient'];
        if (rec is int) recipientId = rec; else if (rec != null) recipientId = int.tryParse(rec.toString()) ?? 0;
        final routedOtherId = (eventUserId == _currentUserId && recipientId != 0) ? recipientId : eventUserId;

        if (!_typingControllers.containsKey(routedOtherId)) {
          _typingControllers[routedOtherId] = StreamController<bool>.broadcast();
        }
        final isTyping = (type == 'TYPING_START');
        if (eventUserId == _currentUserId) {
          print('[TYPING] ignored_self userId=$eventUserId');
          return;
        }
        print('[TYPING] UPDATE routedChat otherUser=$routedOtherId user=$eventUserId isTyping=$isTyping');
        _chatStore?.setTyping(routedOtherId, isTyping);
        _typingControllers[routedOtherId]!.add(isTyping);
        return;
      }

      // Otherwise treat as a message-like frame
      final msgData = data as Map<String, dynamic>;
      final message = Message.fromJson(msgData);
      print('[CHAT] MESSAGE_IN id=${message.id} from=${message.senderId} to=${message.recipientId}');

      final otherId = (message.senderId == _currentUserId) ? message.recipientId : message.senderId;

      // Deliver to any legacy per-conversation message listeners
      final listeners = _messageListeners[otherId];
      if (listeners != null && listeners.isNotEmpty) {
        print('[CHAT] DISPATCH id=${message.id} toListeners=${listeners.length} otherId=$otherId');
        for (var listener in listeners) {
          try {
            listener(message);
          } catch (e) {
            print('[CHAT] LISTENER_ERROR $e');
          }
        }
      }

      // Add to ChatStore first (global state)
      _chatStore?.addIncomingMessage(message, _currentUserId);

      // Also ensure the global conversation buffer is updated so UI streams always receive messages
      final buf = _conversationBuffers.putIfAbsent(otherId, () => <Message>[]);
      final exists = buf.any((m) => (m.clientMessageId != null && m.clientMessageId == message.clientMessageId) || (m.id != 0 && m.id == message.id));
      if (!exists) {
        buf.add(message);
        final listCtrl = _conversationListControllers.putIfAbsent(otherId, () => StreamController<List<Message>>.broadcast());
        try {
          listCtrl.add(List<Message>.from(buf));
        } catch (_) {}
      }

      // Also forward to per-message conversation controller if present
      final convController = _conversationControllers[otherId];
      if (convController != null && !convController.isClosed) {
        convController.add(message);
      }

      // If there were no legacy listeners, keep pending for backward compatibility
      if (listeners == null || listeners.isEmpty) {
        print('[CHAT] NO_LISTENERS otherId=$otherId; storing to pending');
        if (!_pendingMessages.containsKey(otherId)) {
          _pendingMessages[otherId] = [];
        }
        _pendingMessages[otherId]!.add(message);
      }
    } catch (e, st) {
      print('[CHAT] MESSAGE_IN parse_error: $e\n$st');
    }
  }

  void _onDisconnect(StompFrame frame) {
    print('[WS] DISCONNECTED');
    _isConnected = false;
    _notifyConnectionListeners(false);
  }

  void _onStompError(StompFrame frame) {
    print('[WS] STOMP_ERROR ${frame.body}');
  }

  void _onWebSocketError(dynamic error) {
    print('[WS] ERROR $error');
    _isConnected = false;
    _notifyConnectionListeners(false);
  }

  /// Subscribe to messages for a specific conversation
  void subscribeToConversation(
    int otherUserId,
    OnMessageReceived onMessageReceived,
  ) {
    if (!_isConnected) {
      print('[WS] NOT_CONNECTED cannot subscribe to conversation otherUserId=$otherUserId');
      return;
    }

    // Add listener
    if (!_messageListeners.containsKey(otherUserId)) {
      _messageListeners[otherUserId] = [];
    }
    _messageListeners[otherUserId]!.add(onMessageReceived);

    // If there are pending messages that arrived before subscription, flush them
    final pending = _pendingMessages[otherUserId];
    if (pending != null && pending.isNotEmpty) {
      print('[CHAT] FLUSH_PENDING count=${pending.length} otherUserId=$otherUserId');
      for (var m in pending) {
        try {
          onMessageReceived(m);
        } catch (e) {
          print('[CHAT] PENDING_LISTENER_ERROR $e');
        }
      }
      _pendingMessages.remove(otherUserId);
    }

    // Subscribe once to the user message queue and fan-out to the right conversation listeners.
    if (!_userQueueSubscribed) {
      _stompClient.subscribe(
        destination: '/user/queue/messages',
        callback: (frame) {
          try {
            print('[CHAT] MESSAGE_IN frame=${frame.body}');
            final msgData = json.decode(frame.body ?? '{}');
            final message = Message.fromJson(msgData);
            print('[CHAT] MESSAGE_IN id=${message.id} from=${message.senderId} to=${message.recipientId}');

            // Determine the other participant of this message relative to current user
            final otherId = (message.senderId == _currentUserId)
                ? message.recipientId
                : message.senderId;

            final listeners = _messageListeners[otherId];
            if (listeners != null) {
              print('[CHAT] DISPATCH id=${message.id} listeners=${listeners.length} otherId=$otherId');
              for (var listener in listeners) {
                try {
                  listener(message);
                } catch (e) {
                  print('[CHAT] LISTENER_ERROR $e');
                }
              }
            } else {
              print('[CHAT] NO_LISTENERS otherId=$otherId');
            }
          } catch (e, st) {
            print('[CHAT] MESSAGE_IN parse_error: $e\n$st');
          }
        },
      );
      _userQueueSubscribed = true;
      print('[WS] SUBSCRIBED /user/queue/messages');
    }

    print('[WS] ADDED_LISTENER otherUserId=$otherUserId');
  }

  /// Subscribe to realtime notifications for the current user.
  void subscribeToNotifications(OnNotificationReceived listener) {
    if (!_isConnected) {
      print('[WS] NOT_CONNECTED cannot subscribe to notifications');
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
            print('[WS] NOTIFICATION_PARSE_ERROR $e');
          }
        },
      );
      _notificationQueueSubscribed = true;
      print('[WS] SUBSCRIBED /user/queue/notifications');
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
    // clear subscription-ready flag when UI unsubscribes
    if (_subscriptionReady.containsKey(otherUserId)) {
      _subscriptionReady.remove(otherUserId);
      _activeConversationSubscriptions.remove(otherUserId);
      print('[WS] CHAT_UNSUBSCRIBED chatId=$otherUserId');
    }
  }

  /// Returns true if we have an active conversation subscription for the given other user id.
  bool isConversationActive(int otherUserId) {
    return _activeConversationSubscriptions.contains(otherUserId);
  }

  /// Returns true if the client has an active STOMP subscription to `/topic/chat/{chatId}`
  bool isSubscriptionReady(int chatId) {
    return _subscriptionReady[chatId] == true;
  }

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
