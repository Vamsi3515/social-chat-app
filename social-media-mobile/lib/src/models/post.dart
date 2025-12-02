import 'selected_media.dart';

class Post {
  final String id;
  final String authorName;
  final DateTime timestamp;
  final String content;
  final List<SelectedMedia> media;
  final int likes;
  final int comments;

  const Post({
    required this.id,
    required this.authorName,
    required this.timestamp,
    required this.content,
    this.media = const [],
    this.likes = 0,
    this.comments = 0,
  });

  String get initials {
    final parts = authorName.split(' ');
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
}

final mockPosts = <Post>[
  Post(
    id: 'p1',
    authorName: 'John Doe',
    timestamp: DateTime.now().subtract(const Duration(hours: 2)),
    content: 'Just had an amazing day at the beach! The sunset was incredible 🌅',
    likes: 124,
    comments: 12,
  ),
  Post(
    id: 'p2',
    authorName: 'Sarah Wilson',
    timestamp: DateTime.now().subtract(const Duration(hours: 4)),
    content: 'Coffee and code - perfect combination for a productive morning! ☕️',
    likes: 98,
    comments: 8,
  ),
  Post(
    id: 'p3',
    authorName: 'Alex Green',
    timestamp: DateTime.now().subtract(const Duration(days: 1)),
    content: 'Hiked a new trail today — the views were worth every step.',
    likes: 76,
    comments: 5,
  ),
];
