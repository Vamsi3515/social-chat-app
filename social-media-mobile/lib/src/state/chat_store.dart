import 'package:flutter/foundation.dart';
import '../models/message.dart';

/// Global reactive state store for chat messages, presence, and typing indicators.
/// WebSocketService updates this store; UI consumes via ChangeNotifier/Provider.
class ChatStore extends ChangeNotifier {
  // Map from otherUserId to their conversation messages
  final Map<int, List<Message>> _messagesByUser = {};
  
  // Map from userId to online status
  final Map<int, bool> _onlineStatus = {};
  
  // Map from otherUserId to typing status
  final Map<int, bool> _typingStatus = {};

  /// Get messages for a specific user conversation
  List<Message> messagesForUser(int otherUserId) {
    return _messagesByUser[otherUserId] ?? [];
  }

  /// Get all conversations (map of otherUserId → messages)
  Map<int, List<Message>> get allConversations => Map.unmodifiable(_messagesByUser);

  /// Get online status for a user
  bool isUserOnline(int userId) {
    return _onlineStatus[userId] ?? false;
  }

  /// Get online status map snapshot
  Map<int, bool> get onlineStatus => Map.unmodifiable(_onlineStatus);

  /// Get typing status for a conversation
  bool isUserTyping(int otherUserId) {
    return _typingStatus[otherUserId] ?? false;
  }

  /// Add an incoming message (from WebSocket or REST)
  void addIncomingMessage(Message msg, int currentUserId) {
    // Compute otherUserId: if we sent it, otherId = receiver; else otherId = sender
    final otherUserId = (msg.senderId == currentUserId) ? msg.recipientId : msg.senderId;
    
    final messages = _messagesByUser.putIfAbsent(otherUserId, () => []);
    
    // Avoid duplicates by clientMessageId or id
    final exists = messages.any((m) =>
        (m.clientMessageId != null && m.clientMessageId == msg.clientMessageId) ||
        (m.id != 0 && m.id == msg.id));
    
    if (!exists) {
      messages.add(msg);
      notifyListeners();
    }
  }

  /// Add an outgoing message (optimistic or confirmed)
  void addOutgoingMessage(Message msg, int currentUserId) {
    addIncomingMessage(msg, currentUserId);
  }

  /// Add multiple initial messages (from REST load)
  void addInitialMessages(int otherUserId, List<Message> messages) {
    final buf = _messagesByUser.putIfAbsent(otherUserId, () => []);
    var changed = false;
    for (var msg in messages) {
      final exists = buf.any((m) =>
          (m.clientMessageId != null && m.clientMessageId == msg.clientMessageId) ||
          (m.id != 0 && m.id == msg.id));
      if (!exists) {
        buf.add(msg);
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  /// Mark messages as read in the store (update isRead flag)
  void markMessagesRead(int otherUserId, {List<int>? messageIds, List<String>? clientMessageIds}) {
    final messages = _messagesByUser[otherUserId];
    if (messages == null || messages.isEmpty) return;

    var changed = false;
    if (messageIds != null && messageIds.isNotEmpty) {
      for (var id in messageIds) {
        final idx = messages.indexWhere((m) => m.id == id);
        if (idx >= 0 && !messages[idx].isRead) {
          messages[idx] = messages[idx].copyWith(isRead: true);
          changed = true;
        }
      }
    }
    if (clientMessageIds != null && clientMessageIds.isNotEmpty) {
      for (var cid in clientMessageIds) {
        final idx = messages.indexWhere((m) => m.clientMessageId == cid);
        if (idx >= 0 && !messages[idx].isRead) {
          messages[idx] = messages[idx].copyWith(isRead: true);
          changed = true;
        }
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  /// Set user online/offline status
  void setUserOnline(int userId, bool isOnline) {
    final prev = _onlineStatus[userId];
    _onlineStatus[userId] = isOnline;
    if (prev != isOnline) {
      if (isOnline) {
        print('[PRESENCE] userId=$userId ONLINE');
      } else {
        print('[PRESENCE] userId=$userId OFFLINE');
      }
      notifyListeners();
    }
  }

  /// Set typing status for a conversation
  void setTyping(int otherUserId, bool isTyping) {
    if (isTyping) {
      if (_typingStatus[otherUserId] != true) {
        _typingStatus[otherUserId] = true;
        notifyListeners();
      }
    } else {
      if (_typingStatus.remove(otherUserId) != null) {
        notifyListeners();
      }
    }
  }

  /// Clear all state (for logout or testing)
  void clear() {
    _messagesByUser.clear();
    _onlineStatus.clear();
    _typingStatus.clear();
    notifyListeners();
  }
}
