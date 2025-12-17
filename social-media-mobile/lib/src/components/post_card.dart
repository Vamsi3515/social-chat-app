import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../models/post.dart';
import '../screens/fullscreen_media/fullscreen_image_viewer.dart';
import '../screens/fullscreen_media/fullscreen_video_player.dart';
 import 'post_actions_widget.dart';

class PostCard extends StatefulWidget {
  final Post post;
  final int index;

  const PostCard({super.key, required this.post, required this.index});

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<Offset> _offsetAnim;
  late final Animation<double> _opacityAnim;

  @override
  void initState() {
    super.initState();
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text(
                    'Liked by ${widget.post.authorName.toLowerCase().replaceAll(' ', '_')} and ${widget.post.likes} others',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.textTheme.bodySmall?.color),
                  ),
                ),
                const Divider(height: 1),
                PostActionsWidget(post: widget.post),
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
    // Show video thumbnail instead of initializing video player
    // This prevents MediaCodec resource exhaustion
    return Container(
      color: Colors.black,
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              color: Colors.grey[800],
              child: const Center(
                child: Icon(
                  Icons.play_circle_filled,
                  color: Colors.white,
                  size: 64,
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black.withOpacity(0.8), Colors.transparent],
                  ),
                ),
                padding: const EdgeInsets.all(8),
                child: const Text(
                  'Tap to watch video',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImage() {
    // Ensure full URL for images too
    String imageUrl = widget.url;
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
        print('Image load error: $error');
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

class _PostHeader extends StatelessWidget {
  final Post post;

  const _PostHeader({required this.post});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          post.profilePicUrl != null && post.profilePicUrl!.isNotEmpty
              ? CircleAvatar(
                  radius: 20,
                  backgroundImage: NetworkImage(
                    post.profilePicUrl!.startsWith('http')
                        ? post.profilePicUrl!
                        : 'http://192.168.31.74:8080/api/social${post.profilePicUrl}',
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
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(post.authorName,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(post.timeAgo, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
    );
  }
}

