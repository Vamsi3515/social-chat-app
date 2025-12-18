import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/post.dart';
import '../../services/api_service.dart';
import '../../services/post_service.dart';

class UserProfileScreen extends ConsumerStatefulWidget {
  final int userId;
  final String? userName;

  const UserProfileScreen({
    super.key,
    required this.userId,
    this.userName,
  });

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen> {
  bool _isLoading = true;
  String? _errorMessage;

  String _fullName = '';
  String _username = '';
  String _bio = '';
  String? _profilePicUrl;
  int _postsCount = 0;
  int _followersCount = 0;
  int _followingCount = 0;
  List<Post> _userPosts = [];
  
  bool _isFollowing = false;
  bool _isFollowLoading = false;
  bool _followRequested = false;
  int? _currentUserId;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      print('\n========== LOAD USER PROFILE ==========');
      print('userId: ${widget.userId}');

      // Get current user ID
      _currentUserId = await ApiService.getUserId();

      // Fetch user profile
      final profile = await ApiService.getUserProfile(widget.userId);
      print('Profile received: ${profile['fullName']}');

      if (mounted) {
        setState(() {
          _fullName = profile['fullName'] ?? '';
          _username = profile['username'] ?? '';
          _bio = profile['bio'] ?? '';
          _profilePicUrl = profile['profilePictureUrl'];
          _postsCount = profile['postsCount'] ?? 0;
          _followersCount = profile['followersCount'] ?? 0;
          _followingCount = profile['followingCount'] ?? 0;
          _isLoading = false;
        });

        // Load user posts
        await _loadUserPosts();

        // Check follow status if not current user
        if (_currentUserId != widget.userId) {
          await _checkFollowStatus();
        }
      }
    } catch (e) {
      print('Error loading user profile: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadUserPosts() async {
    try {
      final posts = await ApiService.getUserPosts(widget.userId);
      if (mounted) {
        setState(() {
          _userPosts = posts;
        });
      }
    } catch (e) {
      print('Error loading user posts: $e');
    }
  }

  Future<void> _checkFollowStatus() async {
    try {
      final isFollowing = await ApiService.checkFollowStatus(widget.userId);
      if (mounted) {
        setState(() {
          _isFollowing = isFollowing;
        });
      }
    } catch (e) {
      print('Error checking follow status: $e');
    }
  }

  Future<void> _toggleFollow() async {
    setState(() => _isFollowLoading = true);
    try {
      if (_isFollowing) {
        await ApiService.unfollowUser(widget.userId);
      } else {
        // Instead of immediately following, send a follow request.
        await ApiService.sendFollowRequest(widget.userId);
        _followRequested = true;
      }

      if (mounted) {
        setState(() {
          // If we unfollowed, toggle following and adjust count. If we sent a
          // request, following will remain false until accepted by target.
          if (_isFollowing) {
            _isFollowing = false;
            _followersCount = (_followersCount - 1).clamp(0, 999999);
          }
          _isFollowLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isFollowLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: ${e.toString()}')),
        );
      }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final isOwnProfile = _currentUserId == widget.userId;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadUserProfile,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            isOwnProfile ? 'Profile' : _username,
                            style: TextStyle(
                              color: primary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 48),
                    ],
                  ),
                ),
                const Divider(height: 1),
                const SizedBox(height: 18),

                // Loading or Error State
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 60),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error_outline, size: 48, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(_errorMessage!, style: TextStyle(color: Colors.grey[600])),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _loadUserProfile,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Column(
                    children: [
                      // Avatar, name and bio
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18.0),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 54,
                              backgroundImage: _profilePicUrl != null &&
                                      _profilePicUrl!.isNotEmpty
                                  ? NetworkImage(
                                      _profilePicUrl!.startsWith('http')
                                          ? _profilePicUrl!
                                          : 'http://192.168.31.74:8080/api/social$_profilePicUrl',
                                    )
                                  : null,
                              backgroundColor: _profilePicUrl == null ||
                                      _profilePicUrl!.isEmpty
                                  ? primary
                                  : Colors.transparent,
                              child: _profilePicUrl == null ||
                                      _profilePicUrl!.isEmpty
                                  ? Text(
                                      _getInitials(_fullName),
                                      style: theme.textTheme.headlineSmall?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            Text(_fullName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text('@$_username',
                                style: TextStyle(color: Colors.grey[600])),
                            const SizedBox(height: 6),
                            Text(_bio.isEmpty ? 'No bio yet' : _bio,
                                style: TextStyle(color: Colors.grey[600])),
                            const SizedBox(height: 18),

                            // Stats row
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _buildStat(_postsCount.toString(), 'Posts'),
                                _buildStat(_followersCount.toString(), 'Followers'),
                                _buildStat(_followingCount.toString(), 'Following'),
                              ],
                            ),
                            const SizedBox(height: 18),

                            // Follow button (if not own profile)
                            if (!isOwnProfile)
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed:
                                      _isFollowLoading ? null : _toggleFollow,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isFollowing
                                        ? Colors.grey[300]
                                        : primary,
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                  child: _isFollowLoading
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          _isFollowing
                                              ? 'Following'
                                              : (_followRequested ? 'Requested' : 'Follow'),
                                          style: TextStyle(
                                            color: _isFollowing || _followRequested
                                                ? Colors.black
                                                : Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                            const SizedBox(height: 18),
                          ],
                        ),
                      ),

                      // Grid of posts
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18.0),
                        child: _userPosts.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(vertical: 32.0),
                                child: Center(
                                  child: Text(
                                    'No posts yet',
                                    style:
                                        TextStyle(color: Colors.grey[600], fontSize: 16),
                                  ),
                                ),
                              )
                            : GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                padding: const EdgeInsets.only(top: 8, bottom: 24),
                                itemCount: _userPosts.length,
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 14,
                                  childAspectRatio: 1,
                                ),
                                itemBuilder: (context, index) {
                                  return _buildPostTile(_userPosts[index]);
                                },
                              ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStat(String value, String label) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            style: const TextStyle(
                color: Colors.green, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(label,
            style: const TextStyle(color: Colors.grey, fontSize: 12)),
      ],
    );
  }

  Widget _buildPostTile(Post post) {
    final hasMedia = post.imageUrls.isNotEmpty;
    final mediaUrl = hasMedia ? post.imageUrls.first : null;
    final isVideo = mediaUrl != null &&
        (mediaUrl.toLowerCase().endsWith('.mp4') ||
            mediaUrl.toLowerCase().endsWith('.webm') ||
            mediaUrl.toLowerCase().endsWith('.mov'));

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: GestureDetector(
        onTap: () {
          // TODO: Navigate to post detail
        },
        child: hasMedia
            ? Stack(
                fit: StackFit.expand,
                children: [
                  if (isVideo)
                    Container(
                      color: Colors.black,
                      child: const Center(
                        child: Icon(
                          Icons.play_circle_filled,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    )
                  else
                    Image.network(
                      mediaUrl!.startsWith('http')
                          ? mediaUrl
                          : 'http://192.168.31.74:8080/api/social$mediaUrl',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Colors.grey[300],
                          child: const Center(
                            child: Icon(Icons.broken_image, color: Colors.grey),
                          ),
                        );
                      },
                    ),
                ],
              )
            : Container(
                color: Colors.grey[300],
                child: Center(
                  child: Text(
                    post.content.length > 50
                        ? '${post.content.substring(0, 50)}...'
                        : post.content,
                    style: TextStyle(color: Colors.grey[600], fontSize: 10),
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
      ),
    );
  }
}
