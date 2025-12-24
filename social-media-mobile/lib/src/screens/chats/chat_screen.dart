import 'dart:io';
import 'dart:typed_data';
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
  late List<Message> _messages = [];
  final bool _isLoading = false;
  late ChatWebSocketService _webSocketService;
  bool _wsConnected = false;
  int _currentUserId = 0;
  bool _canSendMessages = true;
  bool _isTargetPrivate = false;
  bool _isTargetFollowing = false;
  bool _targetShowActivityStatus = true; // Whether target user shows their online status
  bool _targetShowReadReceipts = true; // Whether target user shows read receipts

  @override
  void initState() {
    super.initState();
    _webSocketService = ChatWebSocketService();

    // Only load messages if not a new chat
    if (!widget.isNewChat) {
      _messagesFuture = _loadMessages();

      // Mark conversation as read
      ApiService.markConversationAsRead(widget.conversation.userId)
          .catchError((_) {});
    } else {
      // For new chat, start with empty messages
      _messagesFuture = Future.value([]);
    }

    // Initialize WebSocket connection for real-time updates
    _initializeWebSocket();

    // Listen to WebSocket connection status
    _webSocketService.addConnectionListener(_onWebSocketConnectionChanged);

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
      if (mounted)
        setState(() {}); // ensure UI alignment updates with current user id

      if (token != null && _currentUserId > 0) {
        await _webSocketService.connect(token, _currentUserId);

        // Subscribe to incoming messages
        _webSocketService.subscribeToConversation(
          widget.conversation.userId,
          _onMessageReceived,
        );
      }
    } catch (e) {
      print('Error initializing WebSocket: $e');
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
    // debug log to confirm callback invocation
    print(
        '[ChatDetailScreen] _onMessageReceived message.id=${message.id} sender=${message.senderId} recipient=${message.recipientId} content=${message.content}');
    setState(() {
      // Add message if it's not already in the list
      if (!_messages.any((m) => m.id == message.id)) {
        _messages.add(message);
        _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      }
    });
    _scrollToBottom();
  }

  Future<List<Message>> _loadMessages() async {
    try {
      final rawMessages =
          await ApiService.getConversation(widget.conversation.userId);
      _messages = rawMessages.map((json) => Message.fromJson(json)).toList();
      // Sort by creation time, oldest first
      _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return _messages;
    } catch (e) {
      print('Error loading messages: $e');
      rethrow;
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

    // Update local state
    setState(() {
      final index = _messages.indexWhere((m) => m.id == msg.id);
      if (index >= 0) {
        // Create a new Message object with isRead = true
        final updatedMsg = Message(
          id: msg.id,
          senderId: msg.senderId,
          senderName: msg.senderName,
          senderProfilePic: msg.senderProfilePic,
          recipientId: msg.recipientId,
          content: msg.content,
          mediaUrl: msg.mediaUrl,
          createdAt: msg.createdAt,
          isRead: true,
        );
        _messages[index] = updatedMsg;
      }
    });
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
      // Send via WebSocket if connected, fallback to REST API
      if (_wsConnected) {
        await _webSocketService.sendMessage(
          widget.conversation.userId,
          messageText,
        );
        print('[Chat] Message sent via WebSocket');
      } else {
        await ApiService.sendMessage(widget.conversation.userId, messageText);
        print('[Chat] Message sent via REST API');
        // Reload messages to show the newly sent message
        setState(() {
          _messagesFuture = _loadMessages();
        });
      }
      _scrollToBottom();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send message: $e'),
          backgroundColor: Colors.red,
        ),
      );
      // Restore the message if sending failed
      _messageController.text = messageText;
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
    // Unsubscribe from WebSocket updates
    _webSocketService.unsubscribeFromConversation(widget.conversation.userId);
    _webSocketService.removeConnectionListener(_onWebSocketConnectionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conv = widget.conversation;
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
                      ? (conv.isOnline ? 'Online' : 'Offline')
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
              child: FutureBuilder<List<Message>>(
                future: _messagesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Error loading messages: ${snapshot.error}'),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _messagesFuture = _loadMessages();
                              });
                            },
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    );
                  }

                  if (_messages.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.message,
                              size: 64, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(
                            'No messages yet. Start a conversation!',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    );
                  }

                  WidgetsBinding.instance
                      .addPostFrameCallback((_) => _scrollToBottom());

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                        vertical: 16, horizontal: 12),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final isMine = msg.senderId == _currentUserId;

                      // Auto-mark message as read when it appears on screen (if not mine and not already read)
                      if (!isMine && !msg.isRead) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _markMessageAsRead(msg);
                        });
                      }

                      return Align(
                        alignment: isMine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          decoration: BoxDecoration(
                            color: isMine
                                ? theme.colorScheme.primary
                                : theme.cardColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Column(
                            crossAxisAlignment: isMine
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              if (msg.mediaUrl != null &&
                                  msg.mediaUrl!.isNotEmpty)
                                _buildMediaBubble(msg, isMine, theme)
                              else
                                GestureDetector(
                                  onTap: () async {
                                    final content = msg.content ?? '';
                                    const prefix = 'FORWARDED_POST:';
                                    if (content.startsWith(prefix)) {
                                      try {
                                        final parts = content.split('|');
                                        final idPart = parts.first
                                            .substring(prefix.length);
                                        final postId = int.tryParse(idPart);
                                        if (postId != null) {
                                          final post =
                                              await ApiService.getPost(postId);
                                          if (!mounted) return;
                                          Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                  builder: (_) =>
                                                      PostDetailScreen(
                                                          post: post)));
                                          return;
                                        }
                                      } catch (e) {
                                        // fallthrough to show text
                                      }
                                    }
                                    // default: do nothing special
                                  },
                                  child: Text(
                                    msg.content,
                                    style: TextStyle(
                                      color: isMine
                                          ? Colors.white
                                          : theme.textTheme.bodyMedium?.color,
                                    ),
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
                                      color: isMine
                                          ? Colors.white70
                                          : Colors.grey[600],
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

    if (msg.isRead) {
      // Double tick for read
      return Icon(
        Icons.done_all,
        size: 14,
        color: Colors.white70,
      );
    } else {
      // Single tick for sent
      return Icon(
        Icons.done,
        size: 14,
        color: Colors.white70,
      );
    }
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
