import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:social_app/src/models/message.dart';
import 'package:social_app/src/models/chat.dart';
import 'package:social_app/src/services/chat_service.dart';
import 'package:social_app/src/providers/chat_providers.dart';
import 'package:social_app/src/providers/conversation_provider.dart';

/// INTEGRATION GUIDE FOR CHAT SCREEN
/// 
/// This file demonstrates how to integrate the new ChatService with your existing ChatScreen.
/// The ChatService handles all WebSocket communication, message persistence, and real-time updates.
///
/// KEY CHANGES:
/// 1. Initialize ChatService in initState with current user details
/// 2. Listen to messageStream for incoming messages
/// 3. Call sendMessage() to send messages (returns optimistic message immediately)
/// 4. Listen to typingStream for typing indicators
/// 5. Listen to readReceiptStream for read confirmations
/// 6. Handle connection status via connectionStatusStream

class ChatScreenWithNewService extends ConsumerStatefulWidget {
  final Conversation conversation;

  const ChatScreenWithNewService({
    Key? key,
    required this.conversation,
  }) : super(key: key);

  @override
  ConsumerState<ChatScreenWithNewService> createState() =>
      _ChatScreenWithNewServiceState();
}

class _ChatScreenWithNewServiceState
    extends ConsumerState<ChatScreenWithNewService> {
  late TextEditingController _messageController;
  late ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _messageController = TextEditingController();
    _scrollController = ScrollController();

    // Initialize ChatService once with current user info
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final chatService = ref.read(chatServiceProvider);

      // TODO: Get current user ID and details from your auth/user provider
      // This should be done once per app lifecycle, not per conversation
      await chatService.initialize(
        userId: '1', // Replace with actual current user ID
        username: 'Current User', // Replace with actual username
        profilePic: null, // Replace with actual profile picture URL
      );

      print('[ChatScreen] ✅ ChatService initialized');
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Send a message
  Future<void> _sendMessage() async {
    if (_messageController.text.isEmpty) return;

    final messageText = _messageController.text.trim();
    _messageController.clear();

    try {
      print('[ChatScreen] 📤 Sending message to recipient ${widget.conversation.userId}');

      // Use the Riverpod provider to send message
      final message = await ref.read(
        sendMessageProvider((
          widget.conversation.userId,
          messageText,
          null, // mediaUrl
        )).future,
      );

      print('[ChatScreen] ✅ Message sent: ${message.clientMessageId}');

      // Scroll to bottom to show the message
      _scrollToBottom();
    } catch (e) {
      print('[ChatScreen] ❌ Error sending message: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send message: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Scroll to bottom of message list
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.conversation.name),
        actions: [
          // Show connection status
          Consumer(
            builder: (context, ref, child) {
              return ref.watch(connectionStatusProvider).when(
                    data: (isConnected) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: Text(
                            isConnected ? '🟢 Connected' : '🔴 Disconnected',
                            style: TextStyle(
                              color: isConnected ? Colors.green : Colors.red,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (err, st) => const SizedBox.shrink(),
                  );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Messages List
          Expanded(
            child: Consumer(
              builder: (context, ref, child) {
                // Watch the conversation state for this recipient
                final conversationState = ref.watch(
                  conversationProvider(widget.conversation.userId),
                );

                // Also listen to incoming messages
                ref.listen(messageStreamProvider, (previous, next) {
                  next.whenData((message) {
                    // Filter: only process messages for current conversation
                    if (message.senderId == widget.conversation.userId ||
                        message.recipientId == widget.conversation.userId) {
                      print('[ChatScreen] 📥 Received message: ${message.id}');

                      // Add/update message in conversation
                      ref
                          .read(conversationProvider(widget.conversation.userId)
                              .notifier)
                          .addMessage(message);
                    }
                  });
                });

                // Listen to read receipts
                ref.listen(readReceiptStreamProvider, (previous, next) {
                  next.whenData((receipt) {
                    print('[ChatScreen] 📖 Read receipt received');
                    ref
                        .read(conversationProvider(widget.conversation.userId)
                            .notifier)
                        .handleReadReceipt(
                          receipt.messageIds,
                          receipt.fromUserId,
                        );
                  });
                });

                // Listen to typing indicators
                ref.listen(typingStreamProvider, (previous, next) {
                  next.whenData((typingEvent) {
                    if (typingEvent.userId == widget.conversation.userId.toString()) {
                      print('[ChatScreen] ⌨️ ${typingEvent.userId} is typing: ${typingEvent.isTyping}');
                      ref
                          .read(conversationProvider(widget.conversation.userId)
                              .notifier)
                          .setTyping(typingEvent.userId, typingEvent.isTyping);
                    }
                  });
                });

                // Build message list
                if (conversationState.messages.isEmpty) {
                  return const Center(
                    child: Text('No messages yet. Start a conversation!'),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  reverse: true,
                  itemCount: conversationState.messages.length,
                  itemBuilder: (context, index) {
                    final message = conversationState.messages[index];
                    return _buildMessageBubble(context, message);
                  },
                );
              },
            ),
          ),

          // Typing indicator
          Consumer(
            builder: (context, ref, child) {
              final conversationState = ref.watch(
                conversationProvider(widget.conversation.userId),
              );

              if (conversationState.typingUsers.isEmpty) {
                return const SizedBox.shrink();
              }

              return Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '${widget.conversation.name} is typing...',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              );
            },
          ),

          // Message Input
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    onChanged: (value) {
                      // Send typing indicator
                      ref.read(
                        sendTypingIndicatorProvider((
                          widget.conversation.userId,
                          value.isNotEmpty,
                        )),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FloatingActionButton(
                  onPressed: _sendMessage,
                  mini: true,
                  child: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Build a single message bubble
  Widget _buildMessageBubble(BuildContext context, Message message) {
    final isMe = message.senderId == int.parse(ref.read(chatServiceProvider).userId ?? '0');

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isMe ? Colors.blue : Colors.grey[300],
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              message.content,
              style: TextStyle(
                color: isMe ? Colors.white : Colors.black,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message.createdAt.toString().split('.')[0],
                  style: TextStyle(
                    fontSize: 10,
                    color: isMe ? Colors.white70 : Colors.grey[600],
                  ),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  Text(
                    message.status == MessageStatus.read
                        ? '✓✓'
                        : message.status == MessageStatus.sent
                            ? '✓'
                            : '⏱',
                    style: TextStyle(
                      fontSize: 10,
                      color: message.status == MessageStatus.read
                          ? Colors.blue
                          : Colors.white70,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// HOW TO INTEGRATE WITH YOUR EXISTING ChatDetailScreen:
/// 
/// 1. In initState():
///    ```dart
///    await ref.read(chatServiceProvider).initialize(
///      userId: currentUserId,
///      username: currentUsername,
///      profilePic: currentProfilePic,
///    );
///    ```
///
/// 2. Replace _sendMessage() with:
///    ```dart
///    Future<void> _sendMessage() async {
///      if (_messageController.text.isEmpty) return;
///      final text = _messageController.text.trim();
///      _messageController.clear();
///      
///      await ref.read(sendMessageProvider((
///        widget.conversation.userId,
///        text,
///        null,
///      )).future;
///    }
///    ```
///
/// 3. Listen to messageStream:
///    ```dart
///    ref.listen(messageStreamProvider, (prev, next) {
///      next.whenData((msg) {
///        ref.read(conversationProvider(otherId).notifier).addMessage(msg);
///      });
///    });
///    ```
///
/// 4. Listen to read receipts:
///    ```dart
///    ref.listen(readReceiptStreamProvider, (prev, next) {
///      next.whenData((receipt) {
///        ref.read(conversationProvider(otherId).notifier)
///          .handleReadReceipt(receipt.messageIds, receipt.fromUserId);
///      });
///    });
///    ```
