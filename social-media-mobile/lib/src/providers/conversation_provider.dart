import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:social_app/src/models/message.dart';
import 'dart:async';

/// State for managing a single conversation
class ConversationState {
  final List<Message> messages;
  final Map<String, TypingEvent> typingUsers; // userId -> TypingEvent
  final Map<int, ReadReceipt> readReceipts; // messageId -> ReadReceipt
  final bool isLoading;

  ConversationState({
    this.messages = const [],
    this.typingUsers = const {},
    this.readReceipts = const {},
    this.isLoading = false,
  });

  ConversationState copyWith({
    List<Message>? messages,
    Map<String, TypingEvent>? typingUsers,
    Map<int, ReadReceipt>? readReceipts,
    bool? isLoading,
  }) {
    return ConversationState(
      messages: messages ?? this.messages,
      typingUsers: typingUsers ?? this.typingUsers,
      readReceipts: readReceipts ?? this.readReceipts,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// StateNotifier for managing a single conversation
class ConversationNotifier extends StateNotifier<ConversationState> {
  ConversationNotifier() : super(ConversationState());

  /// Add a message to the conversation
  void addMessage(Message message) {
    print('[CONVERSATION] 💬 Adding message: ${message.clientMessageId ?? message.id}');

    // Check if this is an update to an existing optimistic message
    final existingIndex = state.messages.indexWhere(
      (m) => m.clientMessageId == message.clientMessageId && m.id == 0,
    );

    if (existingIndex >= 0) {
      print('[CONVERSATION] ♻️ Updating optimistic message at index $existingIndex');
      final updatedMessages = [...state.messages];
      updatedMessages[existingIndex] = message;
      state = state.copyWith(messages: updatedMessages);
    } else {
      print('[CONVERSATION] ➕ Inserting new message');
      state = state.copyWith(
        messages: [message, ...state.messages],
      );
    }
  }

  /// Handle typing indicator
  void setTyping(String userId, bool isTyping) {
    print('[CONVERSATION] ⌨️ User $userId isTyping=$isTyping');

    if (isTyping) {
      state = state.copyWith(
        typingUsers: {
          ...state.typingUsers,
          userId: TypingEvent(userId: userId, isTyping: true),
        },
      );

      // Auto-clear typing after 3 seconds
      Future.delayed(const Duration(seconds: 3), () {
        if (state.typingUsers.containsKey(userId)) {
          clearTyping(userId);
        }
      });
    } else {
      clearTyping(userId);
    }
  }

  /// Clear typing indicator for user
  void clearTyping(String userId) {
    print('[CONVERSATION] ✋ Clearing typing for $userId');
    final updated = {...state.typingUsers};
    updated.remove(userId);
    state = state.copyWith(typingUsers: updated);
  }

  /// Handle read receipt
  void handleReadReceipt(List<int> messageIds, String fromUserId) {
    print('[CONVERSATION] 📖 Marking ${messageIds.length} messages as read by $fromUserId');

    final updatedReceipts = {...state.readReceipts};
    for (final msgId in messageIds) {
      updatedReceipts[msgId] = ReadReceipt(
        messageIds: [msgId],
        fromUserId: fromUserId,
        timestamp: DateTime.now(),
      );
    }

    // Update messages with read status
    final updatedMessages = state.messages.map((msg) {
      if (messageIds.contains(msg.id)) {
        print('[CONVERSATION] ✅ Message ${msg.id} marked as read');
        return msg.copyWith(
          status: MessageStatus.read,
          isRead: true,
          readAt: DateTime.now().toUtc(),
        );
      }
      return msg;
    }).toList();

    state = state.copyWith(
      messages: updatedMessages,
      readReceipts: updatedReceipts,
    );
  }

  /// Clear conversation
  void clear() {
    print('[CONVERSATION] 🧹 Clearing conversation');
    state = ConversationState();
  }
}

/// Provider for managing a single conversation
final conversationProvider =
    StateNotifierProvider.family<ConversationNotifier, ConversationState, int>(
  (ref, recipientId) {
    print('[PROVIDER] 🎯 Creating conversation provider for user $recipientId');
    return ConversationNotifier();
  },
);

/// Helper classes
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
