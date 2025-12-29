enum MessageStatus { sending, sent, read }

class Message {
  final int id; // server message id (0 when not yet assigned)
  final String? clientMessageId; // client-generated id used to reconcile optimistic messages
  final int senderId;
  final String senderName;
  final String? senderProfilePic;
  final int recipientId;
  final String content;
  final String? mediaUrl;
  final MessageStatus status;
  final DateTime createdAt;
  final bool isRead;
  final DateTime? readAt;

  Message({
    required this.id,
    this.clientMessageId,
    required this.senderId,
    required this.senderName,
    this.senderProfilePic,
    required this.recipientId,
    required this.content,
    this.mediaUrl,
    this.status = MessageStatus.sent,
    required this.createdAt,
    required this.isRead,
    this.readAt,
  });

  Message copyWith({
    int? id,
    String? clientMessageId,
    int? senderId,
    String? senderName,
    String? senderProfilePic,
    int? recipientId,
    String? content,
    String? mediaUrl,
    MessageStatus? status,
    DateTime? createdAt,
    bool? isRead,
    DateTime? readAt,
  }) {
    return Message(
      id: id ?? this.id,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderProfilePic: senderProfilePic ?? this.senderProfilePic,
      recipientId: recipientId ?? this.recipientId,
      content: content ?? this.content,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
    );
  }

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as int? ?? 0,
      clientMessageId: (json['messageId'] ?? json['clientMessageId'])?.toString(),
      senderId: json['senderId'] as int? ?? 0,
      senderName: json['senderName'] as String? ?? 'Unknown',
      senderProfilePic: json['senderProfilePictureUrl'] as String?,
      recipientId: (json['receiverId'] as int?) ?? (json['recipientId'] as int?) ?? 0,
      content: json['content'] as String? ?? '',
      mediaUrl: json['mediaUrl'] as String?,
      status: (json['status'] != null)
          ? (json['status'] == 'sending'
              ? MessageStatus.sending
              : (json['status'] == 'read' ? MessageStatus.read : MessageStatus.sent))
          : ((json['id'] as int? ?? 0) == 0 ? MessageStatus.sending : MessageStatus.sent),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now().toUtc(),
      isRead: json['isRead'] as bool? ?? false,
      readAt: json['readAt'] != null
          ? DateTime.parse(json['readAt'] as String)
          : (json['read_at'] != null ? DateTime.parse(json['read_at'] as String) : null),
    );
  }

  String get timeAgo {
    final now = DateTime.now().toUtc();
    final messageTime = createdAt.isUtc ? createdAt : createdAt.toUtc();
    final diff = now.difference(messageTime);

    if (diff.isNegative) return 'now';
    if (diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${messageTime.month}/${messageTime.day}';
  }
}

class Conversation {
  final int userId;
  final String username;
  final String fullName;
  final String? profilePictureUrl;
  final String? lastMessage;
  final DateTime? lastMessageTime;
  final int unreadCount;
  final bool isOnline;

  Conversation({
    required this.userId,
    required this.username,
    required this.fullName,
    this.profilePictureUrl,
    this.lastMessage,
    this.lastMessageTime,
    required this.unreadCount,
    required this.isOnline,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) {
    return Conversation(
      userId: json['userId'] as int? ?? 0,
      username: json['username'] as String? ?? 'Unknown',
      fullName: json['fullName'] as String? ?? 'Unknown',
      profilePictureUrl: json['profilePictureUrl'] as String?,
      lastMessage: (json['lastMessageContent'] as String?) ?? json['lastMessage'] as String?,
      lastMessageTime: json['lastMessageTime'] != null
          ? DateTime.parse(json['lastMessageTime'] as String)
          : null,
      unreadCount: json['unreadCount'] as int? ?? 0,
      isOnline: json['isOnline'] as bool? ?? false,
    );
  }

  String get lastMessagePreview {
    if (lastMessage == null || lastMessage!.isEmpty) {
      return 'No messages yet';
    }
    return lastMessage!.length > 60
        ? '${lastMessage!.substring(0, 60)}...'
        : lastMessage!;
  }

  String get timeAgo {
    if (lastMessageTime == null) return '';

    final now = DateTime.now().toUtc();
    final messageTime = lastMessageTime!.isUtc ? lastMessageTime! : lastMessageTime!.toUtc();
    final diff = now.difference(messageTime);

    if (diff.isNegative) return 'now';
    if (diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';

    return '${messageTime.month}/${messageTime.day}';
  }
}
