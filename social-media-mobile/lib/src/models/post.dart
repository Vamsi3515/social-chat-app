import 'selected_media.dart';

import 'user_profile.dart';

enum PostVisibility { 
  public,       // Anyone can see
  closeFriends  // Only close friends can see
}

class Post {
  final int id;
  final int userId;
  final String authorName;
  final String? profilePicUrl;
  final DateTime timestamp;
  final String content;
  final List<String> imageUrls;
  final List<SelectedMedia> media;
  final int likes;
  final int comments;
  final int shares;
  final int saves;
  final bool isLiked;
  final bool isSaved;
  final List<UserProfile> sampleLikers;
  final PostVisibility? _visibility;  // INTERNAL: nullable with default getter

  const Post({
    required this.id,
    required this.userId,
    required this.authorName,
    this.profilePicUrl,
    required this.timestamp,
    required this.content,
    this.imageUrls = const [],
    this.media = const [],
    this.likes = 0,
    this.comments = 0,
    this.shares = 0,
    this.saves = 0,
    this.isLiked = false,
    this.isSaved = false,
    this.sampleLikers = const [],
    PostVisibility? visibility,  // Accept nullable
  }) : _visibility = visibility ?? PostVisibility.public;  // DEFAULT: public

  /// Safe visibility getter - always returns a valid PostVisibility (never null)
  PostVisibility get visibility => _visibility ?? PostVisibility.public;

  String get initials {
    final parts = authorName.split(' ');
    if (parts.isEmpty || parts.first.isEmpty) return 'U';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  String get timeAgo {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${(diff.inDays / 7).floor()}w';
  }

  factory Post.fromJson(Map<String, dynamic> json) {
    // Use updatedAt if available (for edited posts), otherwise use createdAt
    final updatedAt = json['updatedAt']?.toString();
    final createdAt = json['createdAt']?.toString();
    final timestampStr = updatedAt ?? createdAt;
    final imageUrls = (json['imageUrls'] as List?)
            ?.whereType<String>()
            .toList() ??
        const <String>[];
    final likes = json['likesCount'];
    final comments = json['commentsCount'];
    final shares = json['sharesCount'];
    final saves = json['savesCount'];
    final userIdRaw = json['userId'];
    // Use authorName from backend (which is fullName or username)
    final authorName = json['authorName']?.toString();
    final profilePic = json['authorProfilePictureUrl']?.toString();
    final sampleLikersJson = json['sampleLikers'] as List?;
    final sampleLikers = sampleLikersJson != null
        ? sampleLikersJson.map((e) => UserProfile.fromJson(e as Map<String, dynamic>)).toList()
        : <UserProfile>[];
    
    final parsedTimestamp = timestampStr != null 
        ? _parseUtcTimestamp(timestampStr)
        : DateTime.now().toUtc();
    
    // Parse visibility (backend returns "PUBLIC" or "CLOSE_FRIENDS", default to PUBLIC)
    final visibilityStr = json['visibility']?.toString().toUpperCase() ?? 'PUBLIC';
    PostVisibility visibility = PostVisibility.public;
    if (visibilityStr == 'CLOSE_FRIENDS') {
      visibility = PostVisibility.closeFriends;
    }
    
    print('[Post.fromJson] 📋 Post ID: ${json['id']}, visibility=$visibility, timestampStr=$timestampStr, parsed=$parsedTimestamp, isUtc=${parsedTimestamp.isUtc}');
    
    return Post(
      id: (json['id'] is int) ? json['id'] as int : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      userId: userIdRaw is int ? userIdRaw : int.tryParse(userIdRaw?.toString() ?? '') ?? 0,
      authorName: authorName != null && authorName.isNotEmpty
          ? authorName
          : 'User${json['userId'] ?? ''}',
      profilePicUrl: profilePic,
      timestamp: parsedTimestamp,
      content: (json['content'] ?? '').toString(),
      imageUrls: imageUrls,
      likes: likes is int ? likes : int.tryParse(likes?.toString() ?? '') ?? 0,
      comments: comments is int ? comments : int.tryParse(comments?.toString() ?? '') ?? 0,
      shares: shares is int ? shares : int.tryParse(shares?.toString() ?? '') ?? 0,
      saves: saves is int ? saves : int.tryParse(saves?.toString() ?? '') ?? 0,
      isLiked: json['isLikedByCurrentUser'] == true,
      isSaved: json['isSavedByCurrentUser'] == true,
      media: const [],
      sampleLikers: sampleLikers,
      visibility: visibility,
    );
  }

  /// Parse timestamp from backend and convert to local time
  /// Backend sends LocalDateTime which should be treated as server time
  static DateTime _parseUtcTimestamp(String timestamp) {
    try {
<<<<<<< HEAD
      DateTime parsed;
      // If timestamp already has 'Z' or timezone info, parse normally
      if (timestamp.endsWith('Z') || timestamp.contains('+') || timestamp.contains('T') && timestamp.split('T').last.contains('-')) {
        parsed = DateTime.parse(timestamp).toUtc();
      } else {
        // Otherwise, add 'Z' to indicate it's UTC time
        parsed = DateTime.parse(timestamp + 'Z');
      }
      print('[Post._parseUtcTimestamp] ✅ Parsed "$timestamp" → $parsed (isUtc=${parsed.isUtc})');
      return parsed;
    } catch (e) {
      print('[Post._parseUtcTimestamp] ❌ Error parsing timestamp: $timestamp, error: $e');
      return DateTime.now().toUtc();
=======
      // Parse the timestamp and convert to local time for display
      if (timestamp.endsWith('Z') || timestamp.contains('+') || timestamp.contains('T') && timestamp.split('T').last.contains('-')) {
        return DateTime.parse(timestamp).toLocal();
      }
      // Otherwise, add 'Z' to indicate it's UTC time from server, then convert to local
      return DateTime.parse(timestamp + 'Z').toLocal();
    } catch (e) {
      print('Error parsing timestamp: $timestamp, error: $e');
      return DateTime.now();
>>>>>>> 89869437127da1dfef75e07b23880b37382cbf09
    }
  }
}

final mockPosts = <Post>[
  Post(
    id: 1,
    userId: 1,
    authorName: 'John Doe',
    timestamp: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
    content: 'Just had an amazing day at the beach! The sunset was incredible 🌅',
    likes: 124,
    comments: 12,
    visibility: PostVisibility.public,  // NEW: explicit visibility
  ),
  Post(
    id: 2,
    userId: 2,
    authorName: 'Sarah Wilson',
    timestamp: DateTime.now().toUtc().subtract(const Duration(hours: 4)),
    content: 'Coffee and code - perfect combination for a productive morning! ☕️',
    likes: 98,
    comments: 8,
    visibility: PostVisibility.public,  // NEW: explicit visibility
  ),
  Post(
    id: 3,
    userId: 3,
    authorName: 'Alex Green',
    timestamp: DateTime.now().toUtc().subtract(const Duration(days: 1)),
    content: 'Hiked a new trail today — the views were worth every step.',
    likes: 76,
    comments: 5,
    visibility: PostVisibility.public,  // NEW: explicit visibility
  ),
];
