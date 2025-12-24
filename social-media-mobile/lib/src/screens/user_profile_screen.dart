import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/post.dart';
import '../services/api_service.dart';
import 'post_detail/post_detail_screen.dart';
import 'followers_list_screen.dart';

class UserProfileScreen extends StatefulWidget {
  final int userId;

  const UserProfileScreen({super.key, required this.userId});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
    bool _isPrivate = false;
  late Future<Map<String, dynamic>> _profileFuture;
  late Future<List<Post>> _postsFuture;
  late Future<bool> _followStatusFuture;
  late Future<int> _currentUserIdFuture;
  bool isFollowing = false;
  int? currentUserId;
  bool _followRequested = false;

  @override
  void initState() {
    super.initState();
    _currentUserIdFuture = _loadCurrentUserId();
    _profileFuture = ApiService.getUserProfile(widget.userId);
    _postsFuture = ApiService.getUserPosts(widget.userId);
    _followStatusFuture = ApiService.checkFollowStatus(widget.userId);
  }

  Future<int> _loadCurrentUserId() async {
    try {
      final profile = await ApiService.getMyProfile();
      final id = profile['userId'] as int? ?? profile['id'] as int?;
      if (id != null) {
        setState(() {
          currentUserId = id;
        });
        return id;
      }
      throw Exception('Failed to get current user ID');
    } catch (e) {
      print('Error loading current user ID: $e');
      rethrow;
    }
  }

  Future<void> _toggleFollow() async {
    try {
      // Fetch the latest profile to ensure we have the current privacy status
      final latestProfile = await ApiService.getUserProfile(widget.userId);
      final isPrivate = latestProfile['isPrivate'] as bool? ?? false;
      
      print('Follow Toggle - isPrivate: $isPrivate, isFollowing: $isFollowing, _followRequested: $_followRequested');
      
      if (isFollowing) {
        // Unfollow regardless of privacy
        await ApiService.unfollowUser(widget.userId);
        setState(() {
          isFollowing = false;
          _followRequested = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unfollowed'),
            duration: Duration(seconds: 2),
          ),
        );
      } else if (_followRequested) {
        // Cancel a pending follow request (optional feature)
        print('Canceling follow request...');
        setState(() {
          _followRequested = false;
        });
      } else {
        // Sending follow or follow request
        if (isPrivate) {
          // Private account: send follow request
          print('Sending follow request to private account...');
          await ApiService.sendFollowRequest(widget.userId);
          setState(() {
            _followRequested = true;
            isFollowing = false;
            _isPrivate = isPrivate;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Follow request sent! Waiting for approval.'),
              duration: Duration(seconds: 2),
            ),
          );
        } else {
          // Public account: instant follow
          print('Following public account...');
          await ApiService.followUser(widget.userId);
          setState(() {
            isFollowing = true;
            _followRequested = false;
            _isPrivate = isPrivate;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Now following'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
      
      // Refresh follow status and profile
      setState(() {
        _followStatusFuture = ApiService.checkFollowStatus(widget.userId);
        _profileFuture = ApiService.getUserProfile(widget.userId);
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  bool get isOwnProfile => currentUserId != null && currentUserId == widget.userId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
          'Profile',
          style: TextStyle(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _profileFuture,
        builder: (context, profileSnapshot) {
          if (profileSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (profileSnapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Error loading profile: ${profileSnapshot.error}'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _profileFuture =
                            ApiService.getUserProfile(widget.userId);
                      });
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }


          final profile = profileSnapshot.data ?? {};
          final fullName = profile['fullName'] as String? ?? 'Unknown';
          final bio = profile['bio'] as String? ?? '';
          final profilePictureUrl = profile['profilePictureUrl'] as String?;
          final postsCount = profile['postsCount'] as int? ?? 0;
          final followersCount = profile['followersCount'] as int? ?? 0;
          final followingCount = profile['followingCount'] as int? ?? 0;
          _isPrivate = profile['isPrivate'] as bool? ?? false;

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Profile Header
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Avatar
                          if (profilePictureUrl != null && profilePictureUrl.isNotEmpty)
                            CircleAvatar(
                              radius: 50,
                              backgroundImage: NetworkImage(
                                profilePictureUrl.startsWith('http')
                                    ? profilePictureUrl
                                    : 'http://192.168.31.74:8080/api/social$profilePictureUrl',
                              ),
                            )
                          else
                            CircleAvatar(
                              radius: 50,
                              backgroundColor: theme.colorScheme.primary,
                              child: Text(
                                fullName.isNotEmpty
                                    ? fullName[0].toUpperCase()
                                    : 'U',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          const SizedBox(width: 16),
                          // Stats
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fullName,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    _buildStatColumn('Posts', postsCount, null),
                                    _buildStatColumn(
                                        'Followers', followersCount, () async {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              FollowersListScreen(
                                            userId: widget.userId,
                                            title: 'Followers',
                                            isFollowing: false,
                                          ),
                                        ),
                                      );
                                      // Refresh profile data after returning from followers list
                                      setState(() {
                                        _profileFuture =
                                            ApiService.getUserProfile(widget.userId);
                                        _followStatusFuture =
                                            ApiService.checkFollowStatus(widget.userId);
                                      });
                                    }),
                                    _buildStatColumn(
                                        'Following', followingCount, () async {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              FollowersListScreen(
                                            userId: widget.userId,
                                            title: 'Following',
                                            isFollowing: true,
                                          ),
                                        ),
                                      );
                                      // Refresh profile data after returning from following list
                                      setState(() {
                                        _profileFuture =
                                            ApiService.getUserProfile(widget.userId);
                                        _followStatusFuture =
                                            ApiService.checkFollowStatus(widget.userId);
                                      });
                                    }),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // Bio
                      if (bio.isNotEmpty)
                        Text(
                          bio,
                          style: theme.textTheme.bodyMedium,
                        ),
                      const SizedBox(height: 16),
                      // Follow Button (only if not own profile)
                      FutureBuilder<int>(
                        future: _currentUserIdFuture,
                        builder: (context, userIdSnapshot) {
                          if (userIdSnapshot.connectionState == ConnectionState.waiting) {
                            return const SizedBox.shrink();
                          }

                          final loadedCurrentUserId = userIdSnapshot.data;
                          final isOwn = loadedCurrentUserId != null && loadedCurrentUserId == widget.userId;

                          if (isOwn) {
                            return const SizedBox.shrink();
                          }

                          return FutureBuilder<bool>(
                            future: _followStatusFuture,
                            builder: (context, statusSnapshot) {
                              if (statusSnapshot.hasData) {
                                isFollowing = statusSnapshot.data ?? false;
                              }
                              return SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _toggleFollow,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isFollowing
                                        ? theme.scaffoldBackgroundColor
                                        : theme.colorScheme.primary,
                                    foregroundColor: isFollowing
                                        ? theme.colorScheme.primary
                                        : Colors.white,
                                    side: isFollowing
                                        ? BorderSide(
                                            color: theme.colorScheme.primary,
                                          )
                                        : BorderSide.none,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                  ),
                                  child: Text(
                                    isFollowing
                                        ? 'Unfollow'
                                        : (_followRequested ? 'Requested' : 'Follow'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // Posts Grid or Privacy Notice
                if (_isPrivate && !isOwnProfile && !isFollowing && !_followRequested)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.lock, size: 48, color: theme.colorScheme.primary),
                          const SizedBox(height: 16),
                          Text(
                            'This account is private',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Follow to see their posts.',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  FutureBuilder<List<Post>>(
                    future: _postsFuture,
                    builder: (context, postsSnapshot) {
                      if (postsSnapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: CircularProgressIndicator(),
                        );
                      }

                      if (postsSnapshot.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('Error loading posts: [${postsSnapshot.error}'),
                        );
                      }

                      final posts = postsSnapshot.data ?? [];
                      if (posts.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(
                            child: Text(
                              isOwnProfile
                                  ? 'No posts yet'
                                  : 'This user has no posts',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        );
                      }

                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(8),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                        itemCount: posts.length,
                        itemBuilder: (context, index) {
                          final post = posts[index];
                          final imageUrl = post.imageUrls.isNotEmpty
                              ? post.imageUrls.first
                              : null;

                          return GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      PostDetailScreen(post: post),
                                ),
                              );
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: Colors.grey[200],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: imageUrl != null
                                    ? Image.network(
                                        imageUrl.startsWith('http')
                                            ? imageUrl
                                            : 'http://192.168.31.74:8080/api/social$imageUrl',
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error,
                                            stackTrace) {
                                          return Container(
                                            color: Colors.grey[300],
                                            child: const Icon(
                                              Icons.image,
                                              color: Colors.grey,
                                            ),
                                          );
                                        },
                                      )
                                    : Container(
                                        color: Colors.grey[300],
                                        child: const Icon(
                                          Icons.image,
                                          color: Colors.grey,
                                        ),
                                      ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatColumn(String label, int count, VoidCallback? onTap) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Text(
            count.toString(),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: onTap != null ? theme.colorScheme.primary : null,
            ),
          ),
        ],
      ),
    );
  }
}
