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
    // Debug logging
    print('[MESSAGE] 📨 Parsing message JSON: id=${json['id']}, clientMessageId=${json['clientMessageId']}, senderId=${json['senderId']}');

    // Extract id and clientMessageId early (needed for Message constructor)
    final serverId = json['id'] as int? ?? 0;
    final clientId = (json['messageId'] ?? json['clientMessageId'])?.toString();

    // Determine message status
    MessageStatus status = MessageStatus.sent;
    
    // First, check if backend sends explicit status field (NEW)
    final statusField = json['status'] as String?;
    if (statusField != null) {
      if (statusField == 'sending') {
        status = MessageStatus.sending;
        print('[MESSAGE] 📤 Status: SENDING (from backend)');
      } else if (statusField == 'read') {
        status = MessageStatus.read;
        print('[MESSAGE] 📖 Status: READ (from backend)');
      } else {
        status = MessageStatus.sent;
        print('[MESSAGE] ✅ Status: SENT (from backend)');
      }
    } else {
      // Fallback to inference if status field missing
      if (serverId == 0 && clientId != null) {
        status = MessageStatus.sending;
        print('[MESSAGE] 📤 Status: SENDING (optimistic)');
      } else if (json['isRead'] == true) {
        status = MessageStatus.read;
        print('[MESSAGE] 📖 Status: READ');
      } else {
        status = MessageStatus.sent;
        print('[MESSAGE] ✅ Status: SENT');
      }
    }

    // ✅ FIX TIMESTAMP PARSING
    DateTime parseTimestamp(dynamic ts) {
      if (ts == null) {
        print('[MESSAGE] ⚠️ createdAt is null, using epoch');
        return DateTime(1970, 1, 1).toUtc();
      }
      
      try {
        if (ts is String) {
          // Handle ISO 8601 format (with or without Z)
          final parsed = DateTime.parse(ts);
          // Ensure it's UTC
          final result = parsed.isUtc ? parsed : parsed.toUtc();
          print('[MESSAGE] ✅ Parsed timestamp: $ts → $result (isUtc=${result.isUtc})');
          return result;
        }
      } catch (e) {
        print('[MESSAGE] ❌ Failed to parse timestamp "$ts": $e');
      }
      return DateTime(1970, 1, 1).toUtc();
    }

    final createdAtParsed = parseTimestamp(json['createdAt']);
    final readAtParsed = parseTimestamp(json['readAt'] ?? json['read_at']);

    return Message(
      id: serverId,
      clientMessageId: clientId,
      senderId: json['senderId'] as int? ?? 0,
      senderName: json['senderName'] as String? ?? 'Unknown',
      senderProfilePic: json['senderProfilePictureUrl'] as String?,
      recipientId: (json['receiverId'] as int?) ?? (json['recipientId'] as int?) ?? 0,
      content: json['content'] as String? ?? '',
      mediaUrl: json['mediaUrl'] as String?,
      status: status,
      createdAt: createdAtParsed,
      isRead: json['isRead'] as bool? ?? false,
      readAt: readAtParsed != DateTime(1970, 1, 1).toUtc() ? readAtParsed : null,
    );
  }

  /// Convert message to JSON for sending to server
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clientMessageId': clientMessageId,
      'senderId': senderId,
      'senderName': senderName,
      'senderProfilePictureUrl': senderProfilePic,
      'receiverId': recipientId,
      'content': content,
      'mediaUrl': mediaUrl,
      'status': status.toString().split('.').last,
      'createdAt': createdAt.toIso8601String(),
      'isRead': isRead,
      'readAt': readAt?.toIso8601String(),
    };
  }

  String get timeAgo {
    final now = DateTime.now().toUtc();
    final messageTime = createdAt.isUtc ? createdAt : createdAt.toUtc();
    final diff = now.difference(messageTime);

    // ✅ DEBUG: Log if future or negative
    if (diff.isNegative) {
      print('[MESSAGE] ⚠️ Future message! now=$now msgTime=$messageTime diff=$diff');
      return 'now';
    }

    if (diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    
    // Format date as MMM/d (e.g., "Jan/8")
    return '${_monthName(messageTime.month)}/${messageTime.day}';
  }

  String _monthName(int month) {
    const months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return months[month] ?? 'Jan';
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
