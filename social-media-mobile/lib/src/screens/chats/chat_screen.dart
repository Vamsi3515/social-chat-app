import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../models/message.dart';
import '../../models/chat.dart';
import '../../services/api_service.dart';
import '../../services/chat_websocket_service.dart';
import '../fullscreen_media/fullscreen_image_viewer.dart';
import '../fullscreen_media/fullscreen_video_player.dart';
import 'chat_image_editor.dart';
import '../post_detail/post_detail_screen.dart';
// Removed trimmer flow for now; send picked video directly.
import '../call_screen.dart';

class ChatDetailScreen extends StatefulWidget {
  final Conversation conversation;
  final bool isNewChat;

  const ChatDetailScreen(
      {super.key, required this.conversation, this.isNewChat = false});

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  late Future<List<Message>> _messagesFuture;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final bool _isLoading = false;
  late ChatWebSocketService _webSocketService;
  bool _wsConnected = false;
  int _currentUserId = 0;
  bool _canSendMessages = true;
  bool _isTargetPrivate = false;
  bool _isTargetFollowing = false;
  bool _targetShowActivityStatus =
      true; // Whether target user shows their online status
  bool _targetShowReadReceipts =
      true; // Whether target user shows read receipts
    Timer? _typingTimer;
    bool _isTypingSent = false;
    Timer? _participantTypingTimer;
  bool _participantOnline = false;

  @override
  void initState() {
    super.initState();
    _webSocketService = ChatWebSocketService();

    // Initialize WebSocket connection; UI will use streams from the service
    _initializeWebSocket();

    // Initialize participant online state from conversation
    _participantOnline = widget.conversation.isOnline;

    // Listen to WebSocket connection status
    _webSocketService.addConnectionListener(_onWebSocketConnectionChanged);
    // Subscribe for realtime notifications (read receipts, etc.)
    _webSocketService.subscribeToNotifications(_onNotificationReceived);

    // Evaluate chat permissions based on target's privacy and follow status
    _evaluateChatPermission();
  }

  Future<void> _evaluateChatPermission() async {
    try {
      final profile =
          await ApiService.getUserProfile(widget.conversation.userId);
      final isPrivate = profile['isPrivate'] as bool? ?? false;
      final isFollowing = profile['isFollowing'] as bool? ?? false;
      final showActivityStatus = profile['showActivityStatus'] as bool? ?? true;
      final showReadReceipts = profile['showReadReceipts'] as bool? ?? true;
      if (mounted) {
        setState(() {
          _isTargetPrivate = isPrivate;
          _isTargetFollowing = isFollowing;
          _targetShowActivityStatus = showActivityStatus;
          _targetShowReadReceipts = showReadReceipts;
          _canSendMessages = !isPrivate || isFollowing; // public OR following
        });
      }
    } catch (e) {
      // On failure, default to conservative: block sending
      if (mounted) {
        setState(() {
          _canSendMessages = false;
        });
      }
    }
  }

  Future<void> _initializeWebSocket() async {
    try {
      final token = await ApiService.getToken();
      final profile = await ApiService.getMyProfile();
      _currentUserId = profile['userId'] as int? ?? 0;
      if (mounted) setState(() {}); // ensure UI alignment updates with current user id

      if (token != null && _currentUserId > 0) {
        // Wait for the global websocket service to be ready (connect initiated at app start/login)
        try {
          await _webSocketService.readyFuture;
        } catch (e) {
          print('[Chat] WebSocket readyFuture failed: $e');
        }

        final chatId = widget.conversation.userId; // using other user's id as chatId for 1:1


        // Do not attach imperative listeners here; UI will bind to streams exposed
        // by `ChatWebSocketService` (messagesForUser, typingStream, presenceStream).

        // Load initial messages once via REST and push into stream so UI consumes them from stream
        if (!widget.isNewChat) {
          try {
            final raw = await ApiService.getConversation(widget.conversation.userId);
            final initial = raw.map((j) => Message.fromJson(j)).toList();
            // feed into stream (will be processed by the subscription above)
            _webSocketService.addInitialMessages(chatId, initial);
            // mark as read via REST but do not modify UI directly
            ApiService.markConversationAsRead(widget.conversation.userId).catchError((_) {});

            // After initial messages are fed into stream, mark visible (recent) messages as read
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Future.delayed(const Duration(milliseconds: 300), () async {
                try {
                  // Use service snapshot to determine unread messages
                  final snapshot = _webSocketService.getConversationSnapshot(chatId);
                  final unread = snapshot.where((m) => m.recipientId == _currentUserId && !m.isRead).toList();
                  if (unread.isEmpty) return;
                  final toMark = unread.length <= 20 ? unread : unread.sublist(unread.length - 20);
                  final ids = toMark.where((m) => m.id != 0).map((m) => m.id).toList();
                  final clientIds = toMark.where((m) => m.clientMessageId != null && m.clientMessageId!.isNotEmpty).map((m) => m.clientMessageId!).toList();
                  if (ids.isNotEmpty) {
                    for (var id in ids) print('[READ] emitted messageId=$id');
                  }
                  if (clientIds.isNotEmpty) {
                    for (var cid in clientIds) print('[READ] emitted clientMessageId=$cid');
                  }
                  _webSocketService.sendMessageRead(chatId, messageIds: ids.isNotEmpty ? ids : null, clientMessageIds: clientIds.isNotEmpty ? clientIds : null);
                } catch (e) {
                  print('[Chat] Error marking visible messages read: $e');
                }
              });
            });
          } catch (e) {
            print('[Chat] Error loading initial messages: $e');
          }
        }
      }
    } catch (e) {
      print('[Chat] Error initializing WebSocket: $e');
    }
  }

  // Message handling is now performed inside `ChatWebSocketService` and
  // the UI consumes the conversation list via `messagesForUser(otherUserId)`.

  void _onUserTyping(String text) {
    try {
      final chatId = widget.conversation.userId;
      // If not yet indicated typing, send TYPING_START
      if (!_isTypingSent) {
        _webSocketService.sendTypingStart(chatId);
        _isTypingSent = true;
      }

      // Reset debounce timer to send TYPING_STOP after 1.5s of inactivity
      _typingTimer?.cancel();
      _typingTimer = Timer(const Duration(milliseconds: 1500), () async {
        try {
          await _webSocketService.sendTypingStop(chatId);
        } catch (e) {
          print('[Chat] Error sending TYPING_STOP: $e');
        }
        _isTypingSent = false;
      });
    } catch (e) {
      print('[Chat] Error in typing handler: $e');
    }
  }

  void _onWebSocketConnectionChanged(bool isConnected) {
    setState(() {
      _wsConnected = isConnected;
    });

    if (isConnected) {
      print('[Chat] WebSocket connected');
    } else {
      print('[Chat] WebSocket disconnected');
    }
  }

  void _onMessageReceived(Message message) {
    // legacy handler - not used when chat stream is active
    print('[ChatDetailScreen] _onMessageReceived (legacy)');
  }

  void _onNotificationReceived(Map<String, dynamic> notification) {
    try {
      final type = notification['type'] as String?;
      if (type == 'presence') {
        final userId = (notification['userId'] is int)
            ? notification['userId'] as int
            : int.tryParse(notification['userId']?.toString() ?? '0') ?? 0;
        final isOnline = notification['isOnline'] == true;
        if (userId == widget.conversation.userId) {
          if (mounted) {
            setState(() {
              _participantOnline = isOnline;
            });
          }
        }
        return;
      }
      // typing events are handled via typingStream; ignore legacy notifications
      if (type == 'typing') return;
      if (type == 'read_receipts' || type == 'read_receipt') {
        final fromUserId = notification['fromUserId'] as int?;
        // Only apply if the read receipts are for this conversation
        if (fromUserId != null && fromUserId == widget.conversation.userId) {
          final idsDynamic = notification['messageIds'];
          final clientIdsDynamic = notification['clientMessageIds'];

          final ids = (idsDynamic is List)
              ? idsDynamic
                  .map((e) => (e is int) ? e : int.tryParse(e.toString()) ?? 0)
                  .toList()
              : <int>[];

          final clientIds = (clientIdsDynamic is List)
              ? clientIdsDynamic.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList()
              : <String>[];

              if (ids.isNotEmpty || clientIds.isNotEmpty) {
                // Update buffered conversation in service; UI will rebuild from stream
                _webSocketService.applyReadReceipts(widget.conversation.userId, messageIds: ids.isNotEmpty ? ids : null, clientMessageIds: clientIds.isNotEmpty ? clientIds : null);
              }

          // Log received read receipts
          if (ids.isNotEmpty) {
            for (final id in ids) {
              print('[READ] received messageId=$id');
            }
          }
          if (clientIds.isNotEmpty) {
            for (final cid in clientIds) {
              print('[READ] received clientMessageId=$cid');
            }
          }
        }
      }
    } catch (e) {
      print('[Chat] Error processing notification: $e');
    }
  }

  Future<List<Message>> _loadMessages() async {
    try {
      final rawMessages =
          await ApiService.getConversation(widget.conversation.userId);
      final msgs = rawMessages.map((json) => Message.fromJson(json)).toList();
      // Sort by creation time, oldest first
      msgs.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      // Feed into websocket service buffer so UI streams receive the initial list
      _webSocketService.addInitialMessages(widget.conversation.userId, msgs);
      return msgs;
    } catch (e) {
      print('Error loading messages: $e');
      rethrow;
    }
  }

  void _markVisibleMessagesAsRead() {
    try {
      final chatId = widget.conversation.userId;
      final snapshot = _webSocketService.getConversationSnapshot(chatId);
      final unread = snapshot.where((m) => m.recipientId == _currentUserId && !m.isRead).toList();
      if (unread.isEmpty) return;
      final toMark = unread.length <= 20 ? unread : unread.sublist(unread.length - 20);
      final ids = toMark.where((m) => m.id != 0).map((m) => m.id).toList();
      final clientIds = toMark.where((m) => m.clientMessageId != null && m.clientMessageId!.isNotEmpty).map((m) => m.clientMessageId!).toList();

      // Mark on server (best-effort)
      ApiService.markConversationAsRead(widget.conversation.userId).catchError((_) {});

      // Notify server via websocket; UI will update when MESSAGE_READ notification arrives
      _webSocketService.sendMessageRead(widget.conversation.userId, messageIds: ids.isNotEmpty ? ids : null, clientMessageIds: clientIds.isNotEmpty ? clientIds : null);
    } catch (e) {
      print('[Chat] Error in _markVisibleMessagesAsRead: $e');
    }
  }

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

  void _markMessageAsRead(Message msg) {
    // Mark as read on the backend
    ApiService.markMessageAsRead(msg.id).catchError((e) {
      print('[Chat] Error marking message as read: $e');
    });
    // Update buffered conversation so UI reflects read state immediately
    _webSocketService.applyReadReceipts(widget.conversation.userId, messageIds: [msg.id]);
  }

  Future<void> _sendMessage() async {
    if (!_canSendMessages) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('This account is private. Follow to send messages.')),
      );
      return;
    }
    if (_messageController.text.isEmpty) return;

    final messageText = _messageController.text.trim();
    _messageController.clear();

    try {
      // DO NOT check global websocket connection here. Sending is gated by per-chat subscription.

      final chatId = widget.conversation.userId; // using other user's id as chatId
      final clientMessageId = '${_currentUserId}_${DateTime.now().millisecondsSinceEpoch}';

      // Always attempt send; do not block based on websocket connection state.

      // Create optimistic message and add to stream (UI updates from stream only)
      final optimistic = Message(
        id: 0,
        clientMessageId: clientMessageId,
        senderId: _currentUserId,
        senderName: '',
        senderProfilePic: null,
        recipientId: widget.conversation.userId,
        content: messageText,
        mediaUrl: null,
        createdAt: DateTime.now().toUtc(),
        isRead: false,
      );

      _webSocketService.addOptimisticMessage(chatId, optimistic);

      // Send MESSAGE_SEND; when server broadcasts MESSAGE_RECEIVED the stream will deliver it and replace optimistic
      await _webSocketService.sendChatMessage(chatId, widget.conversation.userId, messageText, clientMessageId, DateTime.now().toUtc());
      print('[Chat] MESSAGE_SEND sent clientId=$clientMessageId');
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send message: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  bool _isImageUrl(String url) {
    final u = url.toLowerCase();
    return u.endsWith('.png') ||
        u.endsWith('.jpg') ||
        u.endsWith('.jpeg') ||
        u.endsWith('.gif') ||
        u.contains('/images/');
  }

  bool _isVideoUrl(String url) {
    final u = url.toLowerCase();
    return u.endsWith('.mp4') ||
        u.endsWith('.mov') ||
        u.endsWith('.m4v') ||
        u.endsWith('.webm') ||
        u.contains('/videos/');
  }

  Future<void> _pickAttachment() async {
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo, color: Colors.green),
                title: const Text('Image'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final picker = ImagePicker();
                  final xfile = await picker.pickImage(
                      source: ImageSource.gallery, imageQuality: 95);
                  if (xfile == null) return;
                  final bytes = await xfile.readAsBytes();
                  final edited = await Navigator.push<Uint8List>(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ChatImageEditor(imageBytes: bytes)));
                  final Uint8List toUpload = edited ?? bytes;
                  final tempDir = await getTemporaryDirectory();
                  final f = File(
                      '${tempDir.path}/chat_img_${DateTime.now().millisecondsSinceEpoch}.jpg');
                  await f.writeAsBytes(toUpload);
                  final url = await ApiService.uploadMedia(f.path);
                  await _sendMediaMessage(url, label: 'photo');
                },
              ),
              ListTile(
                leading: const Icon(Icons.videocam, color: Colors.green),
                title: const Text('Video'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final picker = ImagePicker();
                  final xfile =
                      await picker.pickVideo(source: ImageSource.gallery);
                  if (xfile == null) return;
                  final url = await ApiService.uploadMedia(xfile.path);
                  await _sendMediaMessage(url, label: 'video');
                },
              ),
              // Audio attach removed due to file_picker Android compatibility issues.
            ],
          ),
        );
      },
    );
  }

  Future<void> _sendMediaMessage(String mediaUrl,
      {required String label}) async {
    if (!_canSendMessages) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('This account is private. Follow to send messages.')),
      );
      return;
    }
    try {
      if (_wsConnected) {
        await _webSocketService.sendMessage(
          widget.conversation.userId,
          label,
          mediaUrl: mediaUrl,
        );
      } else {
        await ApiService.sendMessage(widget.conversation.userId, label,
            mediaUrl: mediaUrl);
        setState(() {
          _messagesFuture = _loadMessages();
        });
      }
      _scrollToBottom();
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Failed to send media: $e')));
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    // Cancel typing timer and send typing=false if needed
    _typingTimer?.cancel();
    if (_isTypingSent) {
      try {
        // use explicit stop endpoint
        _webSocketService.sendTypingStop(widget.conversation.userId);
      } catch (e) {
        print('[Chat] Error sending typing=false on dispose: $e');
      }
    }

    // Cancel any timers/listeners owned by the screen
    _participantTypingTimer?.cancel();
    // NOTE: do NOT unsubscribe from the chat topic on dispose.
    // Unsubscribing here caused message loss (NO_LISTENERS) when screens were opened/closed.
    // Keep the server `/topic/chat/{chatId}` subscription alive while the app runs.
    // _webSocketService.unsubscribeFromConversation(widget.conversation.userId);
    _webSocketService.removeConnectionListener(_onWebSocketConnectionChanged);
    _webSocketService.unsubscribeFromNotifications(_onNotificationReceived);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conv = widget.conversation;
    final chatIdForUi = conv.userId;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.cardColor,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.green),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            if (conv.profilePictureUrl != null &&
                conv.profilePictureUrl!.isNotEmpty)
              CircleAvatar(
                radius: 18,
                backgroundImage: NetworkImage(
                  conv.profilePictureUrl!.startsWith('http')
                      ? conv.profilePictureUrl!
                      : 'http://192.168.31.74:8080/api/social${conv.profilePictureUrl}',
                ),
              )
            else
              CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.primary,
                child: Text(
                  conv.fullName.isNotEmpty
                      ? conv.fullName[0].toUpperCase()
                      : 'U',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  conv.fullName,
                  style: TextStyle(
                    color: theme.textTheme.bodyMedium?.color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _targetShowActivityStatus
                      ? (_participantOnline ? 'Online' : 'Offline')
                      : 'Active now',
                  style: TextStyle(
                    color: theme.textTheme.bodySmall?.color,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.call, color: Colors.green),
            onPressed: () {
              final callerId = _currentUserId > 0
                  ? _currentUserId
                  : DateTime.now().millisecondsSinceEpoch.remainder(100000);
              final channel = 'chat_${callerId}_${conv.userId}';
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => CallScreen(
                    channelName: channel,
                    otherUserId: conv.userId,
                    isVideo: false),
              ));
            },
          ),
          IconButton(
            icon: const Icon(Icons.videocam, color: Colors.green),
            onPressed: () {
              final callerId = _currentUserId > 0
                  ? _currentUserId
                  : DateTime.now().millisecondsSinceEpoch.remainder(100000);
              final channel = 'chat_${callerId}_${conv.userId}';
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => CallScreen(
                    channelName: channel,
                    otherUserId: conv.userId,
                    isVideo: true),
              ));
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!_canSendMessages)
              Container(
                width: double.infinity,
                color: Colors.amber[100],
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: const [
                    Icon(Icons.lock, color: Colors.amber),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This account is private. Follow to send messages.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: StreamBuilder<List<Message>>(
                stream: _webSocketService.messagesForUser(chatIdForUi),
                builder: (context, snapshot) {
                  final msgs = snapshot.data ?? <Message>[];
                  if (msgs.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.message, size: 64, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(
                            'No messages yet. Start a conversation!',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                    itemCount: msgs.length,
                    itemBuilder: (context, index) {
                      final msg = msgs[index];
                      final isMine = msg.senderId == _currentUserId;
                      return Align(
                        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          decoration: BoxDecoration(
                            color: isMine ? theme.colorScheme.primary : theme.cardColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Column(
                            crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                            children: [
                              if (msg.mediaUrl != null && msg.mediaUrl!.isNotEmpty)
                                _buildMediaBubble(msg, isMine, theme)
                              else
                                Text(
                                  msg.content,
                                  style: TextStyle(
                                    color: isMine ? Colors.white : theme.textTheme.bodyMedium?.color,
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    msg.timeAgo,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isMine ? Colors.white70 : Colors.grey[600],
                                    ),
                                  ),
                                  if (isMine) ...[
                                    const SizedBox(width: 4),
                                    _buildReadReceipt(msg),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            // Typing indicator (driven by typing stream)
            StreamBuilder<bool>(
              stream: _webSocketService.typingStream(chatIdForUi),
              builder: (context, snapshot) {
                final isTyping = snapshot.data == true;
                if (!isTyping) return const SizedBox.shrink();
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  color: Colors.transparent,
                  child: Text(
                    '${widget.conversation.fullName} is typing…',
                    style: TextStyle(color: Colors.grey[600], fontStyle: FontStyle.italic),
                  ),
                );
              },
            ),
            // Message input
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.cardColor,
                border: Border(top: BorderSide(color: theme.dividerColor)),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.add_circle, color: Colors.green),
                    onPressed: _canSendMessages ? _pickAttachment : null,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      onChanged: _onUserTyping,
                      decoration: InputDecoration(
                        hintText: 'Message...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        filled: true,
                        fillColor: theme.scaffoldBackgroundColor,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                      ),
                      enabled: !_isLoading && _canSendMessages,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.send,
                      color: Colors.green,
                    ),
                    onPressed:
                      (!_isLoading && _canSendMessages) ? _sendMessage : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension _MediaWidgets on _ChatDetailScreenState {
  Widget _buildMediaBubble(Message msg, bool isMine, ThemeData theme) {
    final url = msg.mediaUrl!;
    if (_isImageUrl(url)) {
      // If the message content encodes a forwarded post token, open the post detail instead of image viewer
      final content = msg.content ?? '';
      final forwardedPrefix = 'FORWARDED_POST:';
      if (content.startsWith(forwardedPrefix)) {
        try {
          final parts = content.split('|');
          final token = parts.first; // e.g. FORWARDED_POST:123
          final idStr = token.substring(forwardedPrefix.length);
          final postId = int.tryParse(idStr);
          if (postId != null) {
            return GestureDetector(
              onTap: () async {
                try {
                  final post = await ApiService.getPost(postId);
                  if (!mounted) return;
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => PostDetailScreen(post: post)));
                } catch (e) {
                  // Fallback to image viewer if post load fails
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              FullscreenImageViewer(imageUrl: url)));
                }
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  url,
                  width: 200,
                  height: 200,
                  fit: BoxFit.cover,
                ),
              ),
            );
          }
        } catch (_) {
          // ignore parse errors and fall back to image viewer
        }
      }

      return GestureDetector(
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => FullscreenImageViewer(imageUrl: url))),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            url,
            width: 200,
            height: 200,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    if (_isVideoUrl(url)) {
      return FutureBuilder<Uint8List?>(
        future: VideoThumbnail.thumbnailData(
          video: url,
          imageFormat: ImageFormat.PNG,
          maxWidth: 220,
          quality: 25,
        ),
        builder: (context, snapshot) {
          Widget thumb;
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            thumb = ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                snapshot.data!,
                width: 220,
                height: 140,
                fit: BoxFit.cover,
              ),
            );
          } else {
            thumb = Container(
              width: 220,
              height: 140,
              decoration: BoxDecoration(
                color: isMine ? Colors.white12 : Colors.grey[200],
                borderRadius: BorderRadius.circular(8),
              ),
            );
          }
          return GestureDetector(
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => FullscreenVideoPlayer(videoUrl: url))),
            child: Stack(
              alignment: Alignment.center,
              children: [
                thumb,
                Container(
                  width: 220,
                  height: 140,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.play_circle_fill, color: Colors.green, size: 48),
                    SizedBox(height: 8),
                    Text('Tap to play video',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
          );
        },
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: const [
        Icon(Icons.audiotrack, color: Colors.green),
        SizedBox(width: 6),
        Text('Audio attachment'),
      ],
    );
  }

  Widget _buildReadReceipt(Message msg) {
    // If target user has disabled read receipts, always show single tick
    if (!_targetShowReadReceipts) {
      return Icon(
        Icons.done,
        size: 14,
        color: Colors.white70,
      );
    }
    // Determine delivery/read state for messages sent by current user
    // Show nothing/pending if not yet delivered, single tick when delivered, double tick when read.
    final bool delivered = msg.id != 0;
    final bool read = msg.isRead;

    Widget child;
    if (read) {
      child = Icon(
        Icons.done_all,
        key: const ValueKey('read'),
        size: 14,
        color: Colors.white70,
      );
    } else if (delivered) {
      child = Icon(
        Icons.done,
        key: const ValueKey('delivered'),
        size: 14,
        color: Colors.white70,
      );
    } else {
      child = SizedBox(
        key: const ValueKey('pending'),
        width: 14,
        height: 14,
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
      child: child,
    );
  }
}

/// Compatibility wrapper for old ChatScreen API (used by router)
/// Converts ChatModel to Conversation and delegates to ChatDetailScreen
class ChatScreen extends StatelessWidget {
  final ChatModel chat;

  const ChatScreen({super.key, required this.chat});

  @override
  Widget build(BuildContext context) {
    // Convert ChatModel to Conversation for compatibility
    final conversation = Conversation(
      userId: int.tryParse(chat.id) ?? 0,
      username: chat.name.replaceAll(' ', '').toLowerCase(),
      fullName: chat.name,
      profilePictureUrl: null, // ChatModel doesn't have picture URL
      lastMessage: null,
      lastMessageTime: null,
      unreadCount: 0,
      isOnline: chat.online,
    );

    return ChatDetailScreen(conversation: conversation);
  }
}
