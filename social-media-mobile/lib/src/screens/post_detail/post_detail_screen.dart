import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/post.dart';
import '../../components/post_actions_widget.dart';
import '../fullscreen_media/fullscreen_image_viewer.dart';
import '../fullscreen_media/fullscreen_video_player.dart';

class PostDetailScreen extends ConsumerWidget {
  final Post post;

  const PostDetailScreen({super.key, required this.post});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hasMedia = post.imageUrls.isNotEmpty;
    final mediaUrl = hasMedia ? post.imageUrls.first : null;
    final isVideo = mediaUrl != null &&
        (mediaUrl.toLowerCase().endsWith('.mp4') ||
            mediaUrl.toLowerCase().endsWith('.webm') ||
            mediaUrl.toLowerCase().endsWith('.mov'));

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Post',
          style: TextStyle(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Post Header
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  post.profilePicUrl != null && post.profilePicUrl!.isNotEmpty
                      ? CircleAvatar(
                          radius: 24,
                          backgroundImage: NetworkImage(
                            post.profilePicUrl!.startsWith('http')
                                ? post.profilePicUrl!
                                : 'http://192.168.31.74:8080/api/social${post.profilePicUrl}',
                          ),
                        )
                      : CircleAvatar(
                          backgroundColor: theme.colorScheme.primary,
                          radius: 24,
                          child: Text(
                            post.initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 18,
                            ),
                          ),
                        ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.authorName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          post.timeAgo,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      // Show options menu
                    },
                    icon: const Icon(Icons.more_vert),
                  ),
                ],
              ),
            ),

            // Post Content
            if (post.content.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Text(
                  post.content,
                  style: theme.textTheme.bodyLarge,
                ),
              ),

            // Post Media
            if (hasMedia)
              GestureDetector(
                onTap: () {
                  if (isVideo) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => FullscreenVideoPlayer(
                          videoUrl: mediaUrl!,
                        ),
                      ),
                    );
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => FullscreenImageViewer(
                          imageUrl: mediaUrl!,
                        ),
                      ),
                    );
                  }
                },
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 400),
                  child: _MediaDisplay(url: mediaUrl!),
                ),
              ),

            // Like Count
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              child: Text(
                'Liked by ${post.authorName.toLowerCase().replaceAll(' ', '_')} and ${post.likes} others',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

            const Divider(height: 1),

            // Post Actions
            PostActionsWidget(post: post),

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _MediaDisplay extends StatelessWidget {
  final String url;

  const _MediaDisplay({required this.url});

  bool get _isVideo {
    final lowerUrl = url.toLowerCase();
    return lowerUrl.endsWith('.mp4') ||
        lowerUrl.endsWith('.webm') ||
        lowerUrl.endsWith('.mov');
  }

  @override
  Widget build(BuildContext context) {
    if (_isVideo) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.play_circle_filled,
                color: Colors.white,
                size: 64,
              ),
              Positioned(
                bottom: 16,
                child: Text(
                  'Tap to watch video',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    String imageUrl = url;
    if (!imageUrl.startsWith('http')) {
      imageUrl = 'http://192.168.31.74:8080/api/social$imageUrl';
    }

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
