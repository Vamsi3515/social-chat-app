import 'package:flutter/material.dart';
// removed unused video_player import
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'dart:io';
import 'dart:typed_data';
import '../config/api_config.dart';
import '../models/post.dart';
import '../models/user_profile.dart';
import '../services/api_service.dart';
import '../services/post_service.dart';
import '../screens/create_post/create_post_screen.dart';
import 'package:go_router/go_router.dart';
import '../screens/fullscreen_media/fullscreen_image_viewer.dart';
import '../screens/fullscreen_media/fullscreen_video_player.dart';
 import 'post_actions_widget.dart';
import '../screens/user_profile_screen.dart';
import '../utils/post_timestamp_widget.dart';
import '../state/saved_posts_notifier.dart';

class PostCard extends ConsumerStatefulWidget {
  final Post post;
  final int index;

  const PostCard({super.key, required this.post, required this.index});

  @override
  ConsumerState<PostCard> createState() => _PostCardState();
}

class _PostCardState extends ConsumerState<PostCard> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<Offset> _offsetAnim;
  late final Animation<double> _opacityAnim;
  late int _currentLikeCount;
  late List<UserProfile> _currentSampleLikers;

  @override
  void initState() {
    super.initState();
    _currentLikeCount = widget.post.likes;
    _currentSampleLikers = List.from(widget.post.sampleLikers ?? []);
    _ctl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    final curved = CurvedAnimation(parent: _ctl, curve: Curves.easeOut);
    _offsetAnim = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(curved);
    _opacityAnim = Tween<double>(begin: 0.0, end: 1.0).animate(curved);

    // staggered start
    Future.delayed(Duration(milliseconds: 80 * widget.index), () {
      if (mounted) _ctl.forward();
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // ✅ FIX: Sync local state when post data changes
    // This ensures the UI shows updated data after likes/saves/etc.
    if (oldWidget.post.id == widget.post.id) {
      // Same post, check if likes or likers changed
      if (oldWidget.post.likes != widget.post.likes || 
          oldWidget.post.sampleLikers != widget.post.sampleLikers) {
        print('[PostCard] 🔄 Post data updated: likes ${oldWidget.post.likes} -> ${widget.post.likes}');
        setState(() {
          _currentLikeCount = widget.post.likes;
          _currentSampleLikers = List.from(widget.post.sampleLikers ?? []);
        });
      }
    } else {
      // Different post (widget recycling), reset all state
      print('[PostCard] 🔄 Different post: old=${oldWidget.post.id}, new=${widget.post.id}');
      setState(() {
        _currentLikeCount = widget.post.likes;
        _currentSampleLikers = List.from(widget.post.sampleLikers ?? []);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _opacityAnim,
        child: SlideTransition(
          position: _offsetAnim,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: theme.dividerColor.withAlpha((0.06 * 255).round()),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PostHeader(post: widget.post),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text(widget.post.content,
                      style: theme.textTheme.bodyMedium),
                ),
                if (widget.post.imageUrls.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      final url = widget.post.imageUrls.first;
                      final isVideo = url.endsWith('.mp4') ||
                          url.endsWith('.webm') ||
                          url.endsWith('.mov');
                      
                      if (isVideo) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => FullscreenVideoPlayer(
                              videoUrl: url,
                            ),
                          ),
                        );
                      } else {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => FullscreenImageViewer(
                              imageUrl: url,
                            ),
                          ),
                        );
                      }
                    },
                    child: _MediaDisplay(url: widget.post.imageUrls.first),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: FutureBuilder<int?>(
                    future: ApiService.getUserId(),
                    builder: (context, snapshot) {
                      final likers = _currentSampleLikers;  // Use local state instead of widget.post
                      final likeCount = _currentLikeCount;
                      final currentUserId = snapshot.data;
                      
                      // ✅ FIX Issue 1: Only show "Liked by" when both count > 0 AND sampleLikers has data
                      if (likeCount <= 0 || likers.isEmpty) {
                        return Text(
                          'No likes yet',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.textTheme.bodySmall?.color),
                        );
                      }
                      
                      List<String> likerNames = likers.map((u) {
                        if (currentUserId != null && u.userId == currentUserId) {
                          return 'You';
                        }
                        return u.fullName;
                      }).toList();
                      String text = '';
                      if (likerNames.length == 1) {
                        text = 'Liked by ${likerNames[0]}';
                        if (likeCount > 1) {
                          text += ' and ${likeCount - 1} others';
                        }
                      } else if (likerNames.length == 2) {
                        text = 'Liked by ${likerNames[0]} and ${likerNames[1]}';
                        if (likeCount > 2) {
                          text += ' and ${likeCount - 2} others';
                        }
                      } else {
                        text = 'Liked by ${likerNames[0]}, ${likerNames[1]}';
                        if (likerNames.length > 2) {
                          text += ' and ${likerNames[2]}';
                        }
                        if (likeCount > likerNames.length) {
                          text += ' and ${likeCount - likerNames.length} others';
                        }
                      }
                      return Text(
                        text,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.textTheme.bodySmall?.color),
                      );
                    },
                  ),
                ),
                const Divider(height: 1),
                PostActionsWidget(
                  post: widget.post,
                  onLikeChanged: (newLikeCount) {
                    setState(() {
                      _currentLikeCount = newLikeCount;
                    });
                  },
                  onLikersUpdated: (newLikers) {
                    setState(() {
                      _currentSampleLikers = newLikers;
                    });
                  },
                  onSaveChanged: (isSaved) {
                    // Notify that saved posts have changed
                    ref.read(savedPostsNotifierProvider.notifier).notifySaveChanged();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaDisplay extends StatefulWidget {
  final String url;

  const _MediaDisplay({required this.url});

  @override
  State<_MediaDisplay> createState() => _MediaDisplayState();
}

class _MediaDisplayState extends State<_MediaDisplay> {
  bool get _isVideo {
    final lowerUrl = widget.url.toLowerCase();
    return lowerUrl.endsWith('.mp4') ||
        lowerUrl.endsWith('.webm') ||
        lowerUrl.endsWith('.mov');
  }

  void _openVideoPlayer(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FullscreenVideoPlayer(
          videoUrl: widget.url,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _isVideo ? () => _openVideoPlayer(context) : null,
      child: Container(
        height: 240,
        margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: Colors.grey[200],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: _isVideo ? _buildVideoThumbnail() : _buildImage(),
        ),
      ),
    );
  }

  Widget _buildVideoThumbnail() {
    // Generate and display video thumbnail
    return FutureBuilder<Uint8List?>(
      future: VideoThumbnail.thumbnailData(
        video: widget.url,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 800,
        quality: 75,
      ),
      builder: (context, snapshot) {
        return Stack(
          fit: StackFit.expand,
          children: [
            if (snapshot.hasData && snapshot.data != null)
              Image.memory(
                snapshot.data!,
                fit: BoxFit.cover,
              )
            else if (snapshot.connectionState == ConnectionState.waiting)
              Container(
                color: Colors.grey[800],
                child: const Center(
                  child: CircularProgressIndicator(
                    color: Colors.white,
                  ),
                ),
              )
            else
              Container(
                color: Colors.grey[800],
              ),
            // Play icon overlay
            Center(
              child: Icon(
                Icons.play_circle_filled,
                color: Colors.white.withValues(alpha: 0.9),
                size: 64,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildImage() {
    // S3 URLs are already complete, use them directly
    String imageUrl = widget.url;
    
    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return Center(
          child: CircularProgressIndicator(
            value: loadingProgress.expectedTotalBytes != null
                ? loadingProgress.cumulativeBytesLoaded /
                    loadingProgress.expectedTotalBytes!
                : null,
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) {
                debugPrint('Image load error: $error');
                return Container(
                  color: Colors.grey[300],
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.broken_image, size: 48, color: Colors.grey[600]),
                        const SizedBox(height: 8),
                        Text(
                          'Image not available',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                );
      },
    );
  }
}

class _PostHeader extends ConsumerStatefulWidget {
  final Post post;
  const _PostHeader({required this.post});

  @override
  ConsumerState<_PostHeader> createState() => _PostHeaderState();
}

class _PostHeaderState extends ConsumerState<_PostHeader> {
  int? _currentUserId;
  DateTime? _cachedTimestamp;  // ✅ Nullable to ensure safe initialization

  @override
  void initState() {
    super.initState();
    _cachedTimestamp = widget.post.timestamp;  // ✅ Cache timestamp on init
    _loadUserId();
  }

  Future<void> _loadUserId() async {
    final id = await ApiService.getUserId();
    if (mounted) setState(() => _currentUserId = id);
  }

  @override
  void didUpdateWidget(_PostHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // ✅ FIX: When post object changes (due to list reordering/deletion),
    // update cached timestamp to match the new post
    if (oldWidget.post.id != widget.post.id ||
        oldWidget.post.timestamp != widget.post.timestamp) {
      print('[PostHeader] 🔄 Post updated: old=${oldWidget.post.id}, new=${widget.post.id}, timestamp=${widget.post.timestamp}');
      _cachedTimestamp = widget.post.timestamp;  // ✅ Update cached timestamp
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => UserProfileScreen(userId: post.userId),
                ),
              );
            },
            child: post.profilePicUrl != null && post.profilePicUrl!.isNotEmpty
                ? CircleAvatar(
                    radius: 20,
                    backgroundImage: NetworkImage(
                      post.profilePicUrl!.startsWith('http')
                          ? post.profilePicUrl!
                          : '${ApiConfig.serverUrl}/api/social${post.profilePicUrl}',
                    ),
                  )
                : CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: Text(
                      post.initials,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(post.authorName,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    PostTimestampWidget(timestamp: _cachedTimestamp ?? widget.post.timestamp, style: theme.textTheme.bodySmall),
                    // Close Friends badge
                    if (post.visibility == PostVisibility.CLOSE_FRIENDS) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.green, width: 1),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.star, size: 11, color: Colors.green.shade700),
                            const SizedBox(width: 3),
                            Text(
                              'Close Friends',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) async {
              final isAuthor = _currentUserId != null && _currentUserId == post.userId;
              if (value == 'edit' && isAuthor) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => CreatePostScreen(
                      editingPostId: post.id,
                      initialContent: post.content,
                      initialImageUrls: post.imageUrls,
                      initialVisibility: post.visibility,
                    ),
                  ),
                );
                return;
              }
              if (value == 'delete' && isAuthor) {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Delete post'),
                    content: const Text('Are you sure you want to delete this post?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
                      TextButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Delete')),
                    ],
                  ),
                );
                if (confirmed == true) {
                  try {
                    await ref.read(postProvider.notifier).removePost(post.id);
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post deleted')));
                  } catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
                  }
                }
                return;
              }
              if (value == 'share') {
                final text = post.content + (post.imageUrls.isNotEmpty ? '\n${post.imageUrls.first}' : '');
                await SharePlus.instance.share(ShareParams(text: text));
              }
            },
            itemBuilder: (context) {
              final isAuthor = _currentUserId != null && _currentUserId == post.userId;
              if (isAuthor) {
                return [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  const PopupMenuItem(value: 'share', child: Text('Share')),
                ];
              } else {
                return [
                  const PopupMenuItem(value: 'share', child: Text('Share')),
                ];
              }
            },
          ),
        ],
      ),
    );
  }
}

