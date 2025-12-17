import 'package:flutter/material.dart';
import '../models/post.dart';
import '../services/post_interaction_service.dart';
 import '../screens/comments/comments_screen.dart';

class PostActionsWidget extends StatefulWidget {
  final Post post;
  final Function(bool)? onLikeChanged;
  final Function(bool)? onSaveChanged;
  final Function(int)? onCommentAdded;

  const PostActionsWidget({
    super.key,
    required this.post,
    this.onLikeChanged,
    this.onSaveChanged,
    this.onCommentAdded,
  });

  @override
  State<PostActionsWidget> createState() => _PostActionsWidgetState();
}

class _PostActionsWidgetState extends State<PostActionsWidget> {
  late bool _isLiked;
  late bool _isSaved;
  late int _likesCount;
  late int _savesCount;
  late int _commentsCount;
  bool _liking = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _isLiked = widget.post.isLiked;
    _isSaved = widget.post.isSaved;
    _likesCount = widget.post.likes;
    _savesCount = widget.post.saves;
    _commentsCount = widget.post.comments;
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    
    setState(() => _liking = true);
    try {
      if (_isLiked) {
        await PostInteractionService.unlikePost(widget.post.id);
      } else {
        await PostInteractionService.likePost(widget.post.id);
      }
      
      setState(() {
        _isLiked = !_isLiked;
        _likesCount += _isLiked ? 1 : -1;
      });
      widget.onLikeChanged?.call(_isLiked);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      setState(() => _liking = false);
    }
  }

  Future<void> _toggleSave() async {
    if (_saving) return;
    
    setState(() => _saving = true);
    try {
      if (_isSaved) {
        await PostInteractionService.unsavePost(widget.post.id);
      } else {
        await PostInteractionService.savePost(widget.post.id);
      }
      
      setState(() => _isSaved = !_isSaved);
      widget.onSaveChanged?.call(_isSaved);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: _toggleLike,
            child: Row(
              children: [
                Icon(
                  _isLiked ? Icons.favorite : Icons.favorite_border,
                  size: 18,
                  color: _isLiked ? Colors.red : theme.textTheme.bodySmall?.color,
                ),
                const SizedBox(width: 6),
                Text(
                  _likesCount.toString(),
                  style: TextStyle(color: theme.textTheme.bodySmall?.color),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => CommentsScreen(
                    post: widget.post,
                    onCommentAdded: (count) {
                      setState(() => _commentsCount = count);
                      widget.onCommentAdded?.call(count);
                    },
                  ),
                ),
              );
            },
            child: Row(
              children: [
                Icon(Icons.chat_bubble_outline, size: 18, color: theme.textTheme.bodySmall?.color),
                const SizedBox(width: 6),
                Text(
                  _commentsCount.toString(),
                  style: TextStyle(color: theme.textTheme.bodySmall?.color),
                ),
              ],
            ),
          ),
          const Spacer(),
          IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Share coming soon!')),
              );
            },
            icon: Icon(Icons.send, color: theme.iconTheme.color),
          ),
          IconButton(
            onPressed: _toggleSave,
            icon: Icon(
              _isSaved ? Icons.bookmark : Icons.bookmark_border,
              color: _isSaved ? Colors.orange : theme.iconTheme.color,
            ),
          ),
        ],
      ),
    );
  }
}
