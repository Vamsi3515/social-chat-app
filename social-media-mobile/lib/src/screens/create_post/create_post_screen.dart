import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:video_player/video_player.dart';

import '../../components/media_picker.dart';
import '../../components/media_preview_carousel.dart';
import '../../models/selected_media.dart';
import '../../models/post.dart';
import '../../services/media_service.dart';
import '../../services/post_service.dart';
import '../../services/api_service.dart';
import '../../models/user_search.dart';
import '../../components/tag_people_dialog.dart';
import '../../state/app_state_manager.dart';

class CreatePostScreen extends ConsumerStatefulWidget {
  final int? editingPostId;
  final String? initialContent;
  final List<String>? initialImageUrls; // Add this to pass existing media URLs
  const CreatePostScreen({
    super.key, 
    this.editingPostId, 
    this.initialContent,
    this.initialImageUrls,
  });

  @override
  ConsumerState<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends ConsumerState<CreatePostScreen>
    with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  final _mediaPicker = MediaPicker();
  final List<SelectedMedia> _selected = [];
  bool _uploading = false;
  double _progress = 0.0;
  List<UserSearch> _taggedUsers = [];
  PostVisibility _selectedVisibility = PostVisibility.public;  // NEW: privacy setting
  
  // Track existing media URLs (for editing)
  List<String> _existingMediaUrls = [];
  
  // User profile data
  String _fullName = '';
  String? _profilePicUrl;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialContent != null) {
      _controller.text = widget.initialContent!;
    }
    // Load existing media URLs for editing
    if (widget.initialImageUrls != null) {
      _existingMediaUrls = List.from(widget.initialImageUrls!);
    }
    _loadUserProfile();
  }
  
  Future<void> _loadUserProfile() async {
    try {
      final profile = await ApiService.getMyProfile();
      if (mounted) {
        setState(() {
          _fullName = profile['fullName'] ?? '';
          _profilePicUrl = profile['profilePictureUrl'];
        });
      }
    } catch (e) {
      print('Error loading profile: $e');
    }
  }
  
  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  Future<void> _openPickerSheet() async {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Pick Photos'),
              onTap: () async {
                Navigator.of(c).pop();
                final items = await _mediaPicker.pickImages();
                if (items.isNotEmpty) setState(() => _selected.addAll(items));
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library),
              title: const Text('Pick Video'),
              onTap: () async {
                Navigator.of(c).pop();
                final item = await _mediaPicker.pickVideo();
                if (item != null) setState(() => _selected.add(item));
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take Photo'),
              onTap: () async {
                Navigator.of(c).pop();
                final item = await _mediaPicker.takePhoto();
                if (item != null) setState(() => _selected.add(item));
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam),
              title: const Text('Take Video'),
              onTap: () async {
                Navigator.of(c).pop();
                final item = await _mediaPicker.takeVideo();
                if (item != null) setState(() => _selected.add(item));
              },
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Cancel'),
              onTap: () => Navigator.of(c).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _post() async {
    final content = _controller.text.trim();
    
    // For editing, allow posting if there's existing media (even after deletions)
    // For new posts, require at least one media
    if (widget.editingPostId == null && _selected.isEmpty) {
      Fluttertoast.showToast(
          msg: 'Please attach at least one photo or video to post');
      return;
    }
    
    if (widget.editingPostId != null && _selected.isEmpty && _existingMediaUrls.isEmpty) {
      Fluttertoast.showToast(
          msg: 'Post must have at least one media item');
      return;
    }

    setState(() {
      _uploading = true;
      _progress = 0.0;
    });

    // Upload selected media
    final List<String> uploadedUrls = [];
    if (_selected.isNotEmpty) {
      final total = _selected.length;
      var completed = 0;

      for (final m in _selected) {
        try {
          final url = await MediaService.uploadMedia(m, (p) {
            setState(() {
              _progress = (completed + p) / total;
            });
          });
          uploadedUrls.add(url);
          completed++;
        } catch (e) {
          Fluttertoast.showToast(msg: 'Failed to upload media: $e');
          setState(() {
            _uploading = false;
            _progress = 0.0;
          });
          return;
        }
      }
    }

    var success = false;
    try {
      final actorName = await ApiService.getFullName() ?? 'Someone';
      if (widget.editingPostId != null) {
        // For editing, use newly uploaded media OR keep existing if no new media
        final List<String> finalUrls = uploadedUrls.isNotEmpty 
            ? uploadedUrls  // Use new media (replaces old)
            : _existingMediaUrls; // Keep existing media if no new uploads
        
        await ref.read(postProvider.notifier).editPost(
          widget.editingPostId!,
          content: content,
          imageUrls: finalUrls,
        );
      } else {
        final currentUserId = await ApiService.getUserId();
        final filteredTaggedUserIds = _taggedUsers
            .map((u) => u.userId)
            .where((id) => id > 0 && id != (currentUserId ?? -1))
            .toList();
        await ref.read(postProvider.notifier).addPost(
              content: content,
              imageUrls: uploadedUrls,
              taggedUserIds: filteredTaggedUserIds,
              actorName: actorName,
              visibility: _selectedVisibility == PostVisibility.closeFriends ? 'CLOSE_FRIENDS' : 'PUBLIC',  // NEW: pass visibility
            );
      }
      success = true;
      Fluttertoast.showToast(msg: widget.editingPostId != null ? 'Post updated successfully' : 'Posted successfully');
      if (mounted) {
        // If editing, navigate back to previous screen then go to home
        if (widget.editingPostId != null) {
          Navigator.of(context).popUntil((route) => route.isFirst);
          ref.read(appStateProvider.notifier).goToHomeTab();
        } else {
          // For new posts, just close the modal/screen
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          } else {
            ref.read(appStateProvider.notifier).closeModal();
          }
        }
      }
    } catch (e) {
      Fluttertoast.showToast(msg: 'Failed to post: $e');
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _progress = 0.0;
          if (success) {
            _selected.clear();
            _controller.clear();
          }
        });
      }
    }
  }
  
  // NEW: Show privacy options
  void _showPrivacyOptions() {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('Public'),
              subtitle: const Text('Anyone can see this post'),
              trailing: _selectedVisibility == PostVisibility.public
                  ? Icon(Icons.check, color: theme.primaryColor)
                  : null,
              onTap: () {
                setState(() => _selectedVisibility = PostVisibility.public);
                Navigator.pop(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.people),
              title: const Text('Close Friends'),
              subtitle: const Text('Only close friends can see'),
              trailing: _selectedVisibility == PostVisibility.closeFriends
                  ? Icon(Icons.check, color: theme.primaryColor)
                  : null,
              onTap: () {
                setState(() => _selectedVisibility = PostVisibility.closeFriends);
                Navigator.pop(c);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    // For editing, allow posting if there's existing media or new media
    // For new posts, require new media
    final canPost = widget.editingPostId != null 
        ? (!_uploading && (_existingMediaUrls.isNotEmpty || _selected.isNotEmpty))
        : (_selected.isNotEmpty && !_uploading);

    void _handleBack() {
      // Check if we can pop (opened via Navigator.push)
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        // Opened as modal, close the modal
        ref.read(appStateProvider.notifier).closeModal();
      }
    }

    return PopScope(
      canPop: true,
      child: Scaffold(
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: SafeArea(
            child: Container(
              color: theme.cardColor,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back,
                        color: theme.iconTheme.color ?? Colors.black87),
                    onPressed: _handleBack,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Center(
                      child: Text(
                        widget.editingPostId != null ? 'Edit Post' : 'Create Post',
                        style: TextStyle(
                          color: primary, 
                          fontWeight: FontWeight.w700
                        )
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: ElevatedButton(
                      onPressed: canPost && !_uploading ? _post : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 10),
                      ),
                      child: _uploading
                          ? SizedBox(
                              width: 100,
                              child: LinearProgressIndicator(
                                  value: _progress,
                                  color: Colors.white,
                                  backgroundColor:
                                      primary.withAlpha((0.3 * 255).round())),
                            )
                          : const Text('Post'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar with profile picture
                    _profilePicUrl != null && _profilePicUrl!.isNotEmpty
                        ? CircleAvatar(
                            radius: 22,
                            backgroundImage: NetworkImage(
                              _profilePicUrl!.startsWith('http')
                                  ? _profilePicUrl!
                                  : 'http://192.168.31.74:8080/api/social$_profilePicUrl',
                            ),
                          )
                        : CircleAvatar(
                            radius: 22,
                            backgroundColor: primary,
                            child: Text(
                              _getInitials(_fullName),
                              style: TextStyle(
                                color: theme.textTheme.bodyLarge?.color ??
                                    Colors.white),
                            )),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _controller,
                            maxLines: null,
                            minLines: 5,
                            decoration: InputDecoration(
                              hintText: "What's on your mind?",
                              border: InputBorder.none,
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Wrap(
                                spacing: 8,
                                children: _taggedUsers
                                    .map((u) => Chip(label: Text(u.fullName)))
                                    .toList(),
                              ),
                              Text('${_controller.text.length}/280',
                                  style: TextStyle(
                                      color: theme.textTheme.bodySmall?.color,
                                      fontSize: 12)),
                            ],
                          )
                        ],
                      ),
                    )
                  ],
                ),
                const SizedBox(height: 12),

                // Privacy selector (NEW)
                Container(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: theme.dividerColor),
                    ),
                  ),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _selectedVisibility == PostVisibility.public
                          ? Icons.public
                          : Icons.people,
                      color: theme.primaryColor,
                    ),
                    title: Text(
                      _selectedVisibility == PostVisibility.public
                          ? 'Public'
                          : 'Close Friends',
                      style: theme.textTheme.labelMedium,
                    ),
                    subtitle: Text(
                      _selectedVisibility == PostVisibility.public
                          ? 'Anyone can see this post'
                          : 'Only close friends can see',
                      style: theme.textTheme.bodySmall,
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.arrow_drop_down),
                      onPressed: _showPrivacyOptions,
                    ),
                    onTap: _showPrivacyOptions,
                  ),
                ),
                const SizedBox(height: 12),

                // Display existing media when editing
                if (widget.editingPostId != null && _existingMediaUrls.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Current Media',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: theme.textTheme.bodyLarge?.color,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 120,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: _existingMediaUrls.length,
                          itemBuilder: (context, index) {
                            final url = _existingMediaUrls[index];
                            final isVideo = url.toLowerCase().endsWith('.mp4') ||
                                url.toLowerCase().endsWith('.mov') ||
                                url.toLowerCase().endsWith('.webm');
                            
                            return Container(
                              width: 120,
                              margin: const EdgeInsets.only(right: 8),
                              child: Stack(
                                children: [
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.grey.shade300),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: isVideo
                                          ? Container(
                                              color: Colors.black,
                                              child: const Center(
                                                child: Icon(
                                                  Icons.play_circle_filled,
                                                  color: Colors.white,
                                                  size: 40,
                                                ),
                                              ),
                                            )
                                          : Image.network(
                                              url,
                                              fit: BoxFit.cover,
                                              errorBuilder: (context, error, stackTrace) {
                                                return Container(
                                                  color: Colors.grey.shade200,
                                                  child: const Center(
                                                    child: Icon(Icons.broken_image),
                                                  ),
                                                );
                                              },
                                            ),
                                    ),
                                  ),
                                  // Delete button
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _existingMediaUrls.removeAt(index);
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.red,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),

                // Media area
                if (widget.editingPostId != null && _existingMediaUrls.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Upload New Media (Replaces Current)',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: theme.textTheme.bodyLarge?.color,
                      ),
                    ),
                  ),
                GestureDetector(
                  onTap: _openPickerSheet,
                  child: DottedBox(
                    child: SizedBox(
                      height: 140,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.cloud_upload,
                                size: 36,
                                color: theme.iconTheme.color?.withValues(alpha: 0.5)),
                            const SizedBox(height: 8),
                            Text('Add photos or videos',
                                style: TextStyle(
                                    color: theme.textTheme.bodyMedium?.color)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                MediaPreviewCarousel(
                  items: _selected,
                  onRemove: (m) {
                    setState(() => _selected.removeWhere((e) => e.id == m.id));
                  },
                  onTap: (m) {
                    if (m.type == MediaType.video) {
                      showDialog(
                          context: context,
                          builder: (_) => VideoPreviewDialog(file: m.file));
                    }
                  },
                ),

                const SizedBox(height: 18),

                // action chips
                Row(
                  children: [
                    ActionPill(
                        label: 'Photo',
                        color: Colors.purple.shade100,
                        onTap: () async {
                          final items = await _mediaPicker.pickImages();
                          if (items.isNotEmpty)
                            setState(() => _selected.addAll(items));
                        }),
                    const SizedBox(width: 8),
                    ActionPill(
                        label: 'Video',
                        color: Colors.green.shade50,
                        onTap: () async {
                          final item = await _mediaPicker.pickVideo();
                          if (item != null) setState(() => _selected.add(item));
                        }),
                    const SizedBox(width: 8),
                    ActionPill(
                        label: 'Tag',
                        color: Colors.teal.shade50,
                        onTap: _openTagDialog),
                  ],
                ),

                const SizedBox(height: 12),

                // privacy toggle
                Row(
                  children: [
                    const Text('Privacy:'),
                    const SizedBox(width: 8),
                    ToggleButtons(
                      isSelected: [true, false],
                      onPressed: (i) {},
                      children: const [
                        Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text('Public')),
                        Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text('Friends'))
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openTagDialog() async {
    final sel = await showDialog<List<UserSearch>>(
      context: context,
      builder: (c) => TagPeopleDialog(initiallyTagged: _taggedUsers),
    );
    if (sel != null) setState(() => _taggedUsers = sel);
  }
}

class DottedBox extends StatelessWidget {
  final Widget child;
  const DottedBox({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: theme.dividerColor, width: 1.5, style: BorderStyle.solid)),
      child: child,
    );
  }
}

class ActionPill extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  const ActionPill(
      {super.key,
      required this.label,
      required this.color,
      required this.onTap});
  @override
  Widget build(BuildContext context) {
    final luminance = color.computeLuminance();
    final textColor = luminance > 0.6 ? Colors.black : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(12)),
        child: Text(label,
            style: TextStyle(color: textColor, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class VideoPreviewDialog extends StatefulWidget {
  final File file;
  const VideoPreviewDialog({super.key, required this.file});
  @override
  State<VideoPreviewDialog> createState() => _VideoPreviewDialogState();
}

class _VideoPreviewDialogState extends State<VideoPreviewDialog> {
  late VideoPlayerController _ctl;
  @override
  void initState() {
    super.initState();
    _ctl = VideoPlayerController.file(widget.file)
      ..initialize().then((_) {
        setState(() {});
        _ctl.play();
      });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: AspectRatio(
        aspectRatio: _ctl.value.aspectRatio,
        child: VideoPlayer(_ctl),
      ),
    );
  }
}
