import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'edit_profile_screen.dart';
import '../../services/api_service.dart';
import '../../services/post_service.dart';
import '../../models/post.dart';
import '../post_detail/post_detail_screen.dart';
import '../followers_list_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  bool _isLoading = true;
  String? _errorMessage;
  
  String _fullName = '';
  String _username = '';
  String _bio = '';
  String? _profilePicUrl;
  int _postsCount = 0;
  int _followersCount = 0;
  int _followingCount = 0;
  int _userId = 0;
  List<Post> _userPosts = [];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      print('\n========== PROFILESCREEN _loadProfile ==========');
      // Fetch profile from backend
      final profile = await ApiService.getMyProfile();
      print('\n[PROFILE RECEIVED IN UI]');
      print('fullName: ${profile['fullName']}');
      print('username: ${profile['username']}');
      
      if (mounted) {
        setState(() {
          _fullName = profile['fullName'] ?? '';
          _username = profile['username'] ?? '';
          _bio = profile['bio'] ?? '';
          _profilePicUrl = profile['profilePictureUrl'];
          _postsCount = profile['postsCount'] ?? 0;
          _followersCount = profile['followersCount'] ?? 0;
          _followingCount = profile['followingCount'] ?? 0;
          _userId = profile['userId'] ?? 0;
          print('\n[STATE UPDATED]');
          print('_fullName: $_fullName');
          print('_username: $_username');
          print('_userId: $_userId');
          print('_profilePicUrl: $_profilePicUrl');
          _isLoading = false;
        });
        // Fetch user posts after profile loads
        if (_userId > 0) {
          _loadUserPosts();
        }
      }
    } catch (e) {
      print('\n[ERROR IN _loadProfile]');
      print('Error: $e');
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
      print('\n========== LOADING USER POSTS ==========');
      print('userId: $_userId');
      final posts = await ApiService.getUserPosts(_userId);
      if (mounted) {
        setState(() {
          _userPosts = posts;
          print('Loaded ${_userPosts.length} posts');
        });
      }
    } catch (e) {
      print('Error loading user posts: $e');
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

  Future<void> _editProfile() async {
    final result = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(
        builder: (context) => EditProfileScreen(
          currentFullName: _fullName,
          currentUsername: _username,
          currentBio: _bio,
          currentProfilePicUrl: _profilePicUrl,
        ),
      ),
    );
    
    // If profile was updated, reload from backend AND clear post cache to refresh author info
    if (result != null && mounted) {
      print('\n========== PROFILE UPDATED, CLEARING POST CACHE ==========');
      // Clear the post cache so posts reload with updated author info
      ref.read(postProvider.notifier).clearPosts();
      // Reload profile from backend
      await _loadProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await _loadProfile();
          },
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
                        onPressed: () {
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          } else {
                            try {
                              GoRouter.of(context).go('/home');
                            } catch (_) {
                              Navigator.of(context).maybePop();
                            }
                          }
                        },
                      ),
                      Expanded(
                        child: Center(
                          child: Text('Profile', style: TextStyle(color: primary, fontSize: 20, fontWeight: FontWeight.w800)),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.settings, color: theme.iconTheme.color),
                        onPressed: () {
                          final router = GoRouter.of(context);
                          final current = ModalRoute.of(context)?.settings.name ?? '';
                          const target = '/settings';
                          if (current == target) return;
                          try {
                            (router as dynamic).push(target);
                          } catch (_) {
                            try {
                              router.push(target);
                            } catch (_) {
                              try {
                                (router as dynamic).go(target);
                              } catch (_) {}
                            }
                          }
                        },
                      ),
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
                            onPressed: _loadProfile,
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
                            GestureDetector(
                              onTap: _editProfile,
                              child: Stack(
                                alignment: Alignment.bottomRight,
                                children: [
                                  _profilePicUrl != null && _profilePicUrl!.isNotEmpty
                                      ? CircleAvatar(
                                          radius: 54,
                                          backgroundImage: NetworkImage(
                                            _profilePicUrl!.startsWith('http')
                                                ? _profilePicUrl!
                                                : 'http://192.168.31.74:8080/api/social$_profilePicUrl',
                                          ),
                                        )
                                      : CircleAvatar(
                                          radius: 54,
                                          backgroundColor: theme.colorScheme.primary,
                                          child: Text(
                                            _getInitials(_fullName),
                                            style: theme.textTheme.headlineSmall?.copyWith(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                  Container(
                                    margin: const EdgeInsets.only(right: 4, bottom: 4),
                                    decoration: BoxDecoration(color: theme.cardColor, shape: BoxShape.circle),
                                    child: CircleAvatar(
                                      radius: 14,
                                      backgroundColor: theme.colorScheme.primary,
                                      child: const Icon(Icons.edit, size: 14, color: Colors.white),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(_fullName, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text('@$_username', style: TextStyle(color: Colors.grey[600])),
                            const SizedBox(height: 6),
                            Text(_bio.isEmpty ? 'No bio yet' : _bio, style: TextStyle(color: Colors.grey[600])),
                            const SizedBox(height: 18),

                            // Stats row
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _buildStat(_postsCount.toString(), 'Posts', null),
                                _buildStat(_followersCount.toString(), 'Followers', () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => FollowersListScreen(
                                        userId: _userId,
                                        title: 'Followers',
                                        isFollowing: true,
                                      ),
                                    ),
                                  );
                                  // Refresh profile after returning
                                  await _loadProfile();
                                }),
                                _buildStat(_followingCount.toString(), 'Following', () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => FollowersListScreen(
                                        userId: _userId,
                                        title: 'Following',
                                        isFollowing: false,
                                      ),
                                    ),
                                  );
                                  // Refresh profile after returning
                                  await _loadProfile();
                                }),
                              ],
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
                                    style: TextStyle(color: Colors.grey[600], fontSize: 16),
                                  ),
                                ),
                              )
                            : GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                padding: const EdgeInsets.only(top: 8, bottom: 24),
                                itemCount: _userPosts.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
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

  Widget _buildStat(String value, String label, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: const TextStyle(color: Colors.green, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: onTap != null ? Colors.green : Colors.grey,
              fontSize: 12,
            ),
          ),
        ],
      ),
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
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => PostDetailScreen(post: post),
            ),
          );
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
                      mediaUrl!.startsWith('http') ? mediaUrl : 'http://192.168.31.74:8080/api/social$mediaUrl',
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
