class Message {
  final int id;
  final String? clientMessageId;
  final int senderId;
  final String senderName;
  final String? senderProfilePic;
  final int recipientId;
  final String content;
  final String? mediaUrl;
  final DateTime createdAt;
  final bool isRead;
  Message copyWith({
    int? id,
    int? senderId,
    String? senderName,
    String? senderProfilePic,
    int? recipientId,
    String? content,
    String? mediaUrl,
    DateTime? createdAt,
    bool? isRead,
    String? clientMessageId,
  }) {
    return Message(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderProfilePic: senderProfilePic ?? this.senderProfilePic,
      recipientId: recipientId ?? this.recipientId,
      content: content ?? this.content,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
      clientMessageId: clientMessageId ?? this.clientMessageId,
    );
  }

  Message({
    required this.id,
    this.clientMessageId,
    required this.senderId,
    required this.senderName,
    this.senderProfilePic,
    required this.recipientId,
    required this.content,
    this.mediaUrl,
    required this.createdAt,
    required this.isRead,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as int? ?? 0,
      clientMessageId: json['messageId'] as String?,
      senderId: json['senderId'] as int? ?? 0,
      senderName: json['senderName'] as String? ?? 'Unknown',
      senderProfilePic: json['senderProfilePictureUrl'] as String?,
      // Backend uses `receiverId`; support both keys
      recipientId: (json['receiverId'] as int?) ?? (json['recipientId'] as int?) ?? 0,
      content: json['content'] as String? ?? '',
      mediaUrl: json['mediaUrl'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      isRead: json['isRead'] as bool? ?? false,
    );
  }

  String get timeAgo {
    // Use UTC to avoid timezone issues
    final now = DateTime.now().toUtc();
    final messageTime = createdAt.isUtc ? createdAt : createdAt.toUtc();
    final diff = now.difference(messageTime);

    // Handle negative durations (clock skew)
    if (diff.isNegative) {
      return 'now';
    }

    if (diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    
    return '${createdAt.month}/${createdAt.day}';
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
      // Backend sends `lastMessageContent`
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
    
    // Use UTC to avoid timezone issues
    final now = DateTime.now().toUtc();
    final messageTime = lastMessageTime!.isUtc ? lastMessageTime! : lastMessageTime!.toUtc();
    final diff = now.difference(messageTime);

    // Handle negative durations (clock skew)
    if (diff.isNegative) {
      return 'now';
    }

    if (diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    
    return '${lastMessageTime!.month}/${lastMessageTime!.day}';
  }
}
