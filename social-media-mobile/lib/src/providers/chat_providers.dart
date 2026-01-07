import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';

// TODO: Import local ChatService and Message models when available
// import '../models/message.dart';
// import '../services/chat_service.dart';

/// Provider for ChatService singleton
/// TODO: Implement ChatService
// final chatServiceProvider = Provider<ChatService>((ref) {
//   return ChatService();
// });

/// Initialize chat service with user details
final chatInitializationProvider =
    FutureProvider.family<void, (String userId, String username, String? profilePic)>((
  ref,
  params,
) async {
  final chatService = ref.watch(chatServiceProvider);
  final (userId, username, profilePic) = params;

  print('[RIVERPOD] 🚀 Initializing chat service for user $userId');
  await chatService.initialize(
    userId: userId,
    username: username,
    profilePic: profilePic,
  );
  print('[RIVERPOD] ✅ Chat service initialized');
});

/// Provider for incoming messages stream
final messageStreamProvider = StreamProvider<Message>((ref) {
  final chatService = ref.watch(chatServiceProvider);
  print('[RIVERPOD] 📥 Providing message stream');
  return chatService.messageStream;
});

/// Provider for typing indicators stream
final typingStreamProvider = StreamProvider<TypingEvent>((ref) {
  final chatService = ref.watch(chatServiceProvider);
  print('[RIVERPOD] ⌨️ Providing typing stream');
  return chatService.typingStream;
});

/// Provider for read receipts stream
final readReceiptStreamProvider = StreamProvider<ReadReceipt>((ref) {
  final chatService = ref.watch(chatServiceProvider);
  print('[RIVERPOD] 📖 Providing read receipt stream');
  return chatService.readReceiptStream;
});

/// Provider for connection status stream
final connectionStatusProvider = StreamProvider<bool>((ref) {
  final chatService = ref.watch(chatServiceProvider);
  print('[RIVERPOD] 🔌 Providing connection status stream');
  return chatService.connectionStatusStream;
});

/// Provider to send a message
final sendMessageProvider = FutureProvider.family<Message, (int recipientId, String content, String?)>(
  (ref, params) async {
    final chatService = ref.watch(chatServiceProvider);
    final (recipientId, content, mediaUrl) = params;

    print('[RIVERPOD] 💬 Sending message to $recipientId');
    return chatService.sendMessage(
      recipientId: recipientId,
      content: content,
      mediaUrl: mediaUrl,
    );
  },
);

/// Provider to mark message as read
final markMessageAsReadProvider = FutureProvider.family<void, int>((ref, messageId) async {
  final chatService = ref.watch(chatServiceProvider);

  print('[RIVERPOD] 📖 Marking message $messageId as read');
  await chatService.markMessageAsRead(messageId);
});

/// Provider for sending typing indicator
final sendTypingIndicatorProvider = Provider.family<void, (int recipientId, bool isTyping)>(
  (ref, params) {
    final chatService = ref.watch(chatServiceProvider);
    final (recipientId, isTyping) = params;

    print('[RIVERPOD] ⌨️ Sending typing indicator to $recipientId: $isTyping');
    chatService.sendTypingIndicator(
      recipientId: recipientId,
      isTyping: isTyping,
    );
  },
);

/// Provider for connection status
final isConnectedProvider = Provider<bool>((ref) {
  final chatService = ref.watch(chatServiceProvider);
  return chatService.isConnected;
});
