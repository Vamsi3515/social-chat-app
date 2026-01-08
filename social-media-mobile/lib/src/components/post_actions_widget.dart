import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/post.dart';
import '../services/post_interaction_service.dart';
import '../services/api_service.dart';
import '../screens/comments/comments_screen.dart';
import '../state/saved_posts_notifier.dart';

class PostActionsWidget extends ConsumerStatefulWidget {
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
  ConsumerState<PostActionsWidget> createState() => _PostActionsWidgetState();
}

class _PostActionsWidgetState extends ConsumerState<PostActionsWidget> {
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

  @override
  void didUpdateWidget(PostActionsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Always sync with server data when post data changes (e.g., after refresh)
    // This ensures we show the correct counts from the backend
    if (widget.post.id == oldWidget.post.id) {
      setState(() {
        _isLiked = widget.post.isLiked;
        _isSaved = widget.post.isSaved;
        _likesCount = widget.post.likes;
        _savesCount = widget.post.saves;
        _commentsCount = widget.post.comments;
      });
    }
  }

  Future<void> _openForwardSheet() async {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: _loadFollowings(),
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
            }

            if (snap.hasError) {
              return SizedBox(
                height: 200,
                child: Center(child: Text('Failed to load followings')),
              );
            }

            final list = snap.data ?? [];
            final selected = <int>{};

            return StatefulBuilder(
              builder: (BuildContext stCtx, StateSetter setStateModal) {
                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, left: 12, right: 12, bottom: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Text('Forward to', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: theme.colorScheme.primary)),
                            const Spacer(),
                            IconButton(icon: Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: list.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (_, idx) {
                              final u = list[idx];
                              final uid = (u['userId'] ?? u['id'] ?? u['userID']) is int
                                  ? (u['userId'] ?? u['id'] ?? u['userID']) as int
                                  : int.tryParse((u['userId'] ?? u['id'] ?? '').toString()) ?? 0;
                              final usernameRaw = u['username'] ?? u['actorUsername'] ?? u['userName'];
                              final username = (usernameRaw is String && usernameRaw.trim().isNotEmpty) ? usernameRaw as String : null;
                              final fullNameRaw = u['fullName'] ?? u['actorFullName'] ?? u['name'];
                              final fullName = (fullNameRaw is String && fullNameRaw.trim().isNotEmpty) ? fullNameRaw as String : null;
                              final picRaw = u['profilePictureUrl'] ?? u['actorProfilePictureUrl'] ?? u['avatar'];
                              final pic = (picRaw is String && picRaw.trim().isNotEmpty) ? picRaw as String : null;

                              final checked = selected.contains(uid);

                              final displayName = fullName ?? username ?? 'User';
                              final initials = (fullName ?? username ?? 'U')
                                  .toString()
                                  .split(' ')
                                  .where((s) => s.isNotEmpty)
                                  .map((s) => s[0])
                                  .take(2)
                                  .join()
                                  .toUpperCase();

                              return ListTile(
                                leading: pic != null
                                    ? CircleAvatar(backgroundImage: NetworkImage(pic))
                                    : CircleAvatar(child: Text(initials)),
                                title: Text(displayName),
                                subtitle: username != null ? Text('@$username') : null,
                                trailing: Checkbox(
                                  value: checked,
                                  onChanged: (_) {
                                    setStateModal(() {
                                      if (checked) selected.remove(uid); else selected.add(uid);
                                    });
                                  },
                                ),
                                onTap: () => setStateModal(() {
                                  if (checked) selected.remove(uid); else selected.add(uid);
                                }),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: selected.isEmpty
                                    ? null
                                    : () async {
                                        Navigator.of(ctx).pop();
                                        final snackKey = GlobalKey<ScaffoldMessengerState>();
                                        int success = 0;
                                        for (final rid in selected) {
                                          try {
                                            final media = widget.post.imageUrls.isNotEmpty ? widget.post.imageUrls.first : null;
                                            // Include a machine-readable token so recipients can open the original post
                                            // Also include a short preview of the post content so recipients without media see useful text
                                            final preview = (widget.post.content != null && widget.post.content.isNotEmpty)
                                              ? widget.post.content.trim()
                                              : (widget.post.authorName != null ? 'Post by ${widget.post.authorName}' : 'Forwarded post');
                                            final trimmed = preview.length > 240 ? '${preview.substring(0, 237)}...' : preview;
                                            final text = 'FORWARDED_POST:${widget.post.id}|$trimmed';
                                            await ApiService.sendMessage(rid, text, mediaUrl: media);
                                            success++;
                                          } catch (e) {
                                            // ignore per-recipient failures
                                          }
                                        }
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Forwarded to $success user(s)')));
                                      },
                                child: const Text('Forward'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<List<Map<String, dynamic>>> _loadFollowings() async {
    final myId = await ApiService.getUserId();
    if (myId == null) throw Exception('Not authenticated');
    final list = await ApiService.getFollowing(myId);

    // Enrich entries that lack display names by fetching their profile
    final futures = <Future<void>>[];
    for (var i = 0; i < list.length; i++) {
      final u = list[i];
      final usernameRaw = u['username'] ?? u['actorUsername'] ?? u['userName'];
      final fullNameRaw = u['fullName'] ?? u['actorFullName'] ?? u['name'];
      final hasName = (usernameRaw is String && usernameRaw.trim().isNotEmpty) || (fullNameRaw is String && fullNameRaw.trim().isNotEmpty);
      if (!hasName) {
        final uidVal = u['userId'] ?? u['id'] ?? u['userID'];
        final uid = uidVal is int ? uidVal : int.tryParse(uidVal?.toString() ?? '');
        if (uid != null && uid > 0) {
          futures.add(Future<void>(() async {
            try {
              final profile = await ApiService.getUserProfile(uid);
              if (profile != null) {
                // merge known fields
                u['username'] = profile['username'] ?? u['username'];
                u['fullName'] = profile['fullName'] ?? u['fullName'];
                u['profilePictureUrl'] = profile['profilePictureUrl'] ?? u['profilePictureUrl'];
              }
            } catch (_) {
              // ignore profile fetch errors
            }
          }));
        }
      }
    }

    if (futures.isNotEmpty) await Future.wait(futures);

    return list;
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    
    setState(() => _liking = true);
    
    final previousLikeState = _isLiked;
    final previousLikesCount = _likesCount;
    
    // Only update liked state optimistically, NOT the count
    // The backend handles count increment/decrement, so we don't double count
    setState(() {
      _isLiked = !_isLiked;
    });
    
    try {
      if (previousLikeState) {
        await PostInteractionService.unlikePost(widget.post.id);
      } else {
        await PostInteractionService.likePost(widget.post.id);
      }
      widget.onLikeChanged?.call(_isLiked);
    } catch (e) {
      // Revert on error
      setState(() {
        _isLiked = previousLikeState;
      });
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
      
      // Notify saved posts to refresh in profile screen
      ref.read(savedPostsNotifierProvider.notifier).notifySaveChanged();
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
                      if (mounted) {
                        setState(() => _commentsCount = count);
                        widget.onCommentAdded?.call(count);
                      }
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
            onPressed: () => _openForwardSheet(),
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
