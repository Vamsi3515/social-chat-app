import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../state/app_state_manager.dart';
import 'profile/user_profile_screen.dart';

class FollowersListScreen extends ConsumerStatefulWidget {
  final int userId;
  final String title;
  final bool isFollowing; // true for following list, false for followers list

  const FollowersListScreen({
    super.key,
    required this.userId,
    required this.title,
    required this.isFollowing,
  });

  @override
  ConsumerState<FollowersListScreen> createState() =>
      _FollowersListScreenState();
}

class _FollowersListScreenState extends ConsumerState<FollowersListScreen> {
  late Future<List<Map<String, dynamic>>> _listFuture;
  late Future<int> _currentUserIdFuture;
  int? currentUserId;
  final Set<int> _requestedIds = {}; // locally track outgoing requests

  @override
  void initState() {
    super.initState();
    _currentUserIdFuture = _loadCurrentUserId();
    _listFuture = widget.isFollowing
        ? ApiService.getFollowers(widget.userId)
        : ApiService.getFollowing(widget.userId);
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

  Future<void> _toggleFollow(int targetUserId, bool isCurrentlyFollowing,
      {bool? isPrivate}) async {
    try {
      if (isCurrentlyFollowing) {
        await ApiService.unfollowUser(targetUserId);
        setState(() {
          _requestedIds.remove(targetUserId);
        });
      } else {
        bool private = isPrivate ?? false;
        if (isPrivate == null) {
          final profile = await ApiService.getUserProfile(targetUserId);
          private = profile['isPrivate'] as bool? ?? false;
        }
        if (private) {
          // Check if already requested
          final hasRequest = await ApiService.hasFollowRequest(targetUserId);
          if (!hasRequest) {
            await ApiService.sendFollowRequest(targetUserId);
            setState(() {
              _requestedIds.add(targetUserId);
            });
          }
        } else {
          await ApiService.followUser(targetUserId);
          setState(() {
            _requestedIds.remove(targetUserId);
          });
        }
      }
      setState(() {
        _listFuture = widget.isFollowing
            ? ApiService.getFollowers(widget.userId)
            : ApiService.getFollowing(widget.userId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isCurrentlyFollowing
                ? 'Unfollowed'
                : ((_requestedIds.contains(targetUserId) &&
                        (isPrivate ?? false))
                    ? 'Request sent'
                    : 'Now following'),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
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

  void _handleBack() {
    // Check if this screen was opened via Navigator.push (regular navigation)
    // If not, assume it's a modal and close it via app state
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      ref.read(appStateProvider.notifier).closeModal();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: theme.scaffoldBackgroundColor,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
            onPressed: _handleBack,
          ),
          title: Text(
            widget.title,
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _listFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Error loading list: ${snapshot.error}'),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _listFuture = widget.isFollowing
                              ? ApiService.getFollowers(widget.userId)
                              : ApiService.getFollowing(widget.userId);
                        });
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            }

            final list = snapshot.data ?? [];
            return ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, index) {
                final user = list[index];
                final userId =
                    user['userId'] as int? ?? user['id'] as int? ?? 0;
                return FutureBuilder<Map<String, dynamic>>(
                  future: ApiService.getUserProfile(userId),
                  builder: (context, profileSnapshot) {
                    if (profileSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.dividerColor),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child:
                              const CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    }
                    if (profileSnapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.dividerColor),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('Error loading user'),
                        ),
                      );
                    }
                    final userProfile = profileSnapshot.data ?? {};
                    final username =
                        userProfile['username'] as String? ?? 'Unknown';
                    final fullName =
                        userProfile['fullName'] as String? ?? username;
                    final profilePicUrl =
                        userProfile['profilePictureUrl'] as String?;
                    final isFollowing =
                        userProfile['isFollowing'] as bool? ?? false;
                    final isPrivate =
                        userProfile['isPrivate'] as bool? ?? false;
                    final loadedCurrentUserId = currentUserId;
                    final isOwnProfile = loadedCurrentUserId == userId;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: GestureDetector(
                        onTap: () {
                          final initialRequested =
                              isPrivate && _requestedIds.contains(userId);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => UserProfileScreen(
                                userId: userId,
                                initialFollowRequested: initialRequested,
                              ),
                            ),
                          );
                        },
                        child: Row(
                          children: [
                            if (profilePicUrl != null &&
                                profilePicUrl.isNotEmpty)
                              CircleAvatar(
                                radius: 24,
                                backgroundImage: NetworkImage(
                                  profilePicUrl.startsWith('http')
                                      ? profilePicUrl
                                      : 'http://192.168.31.74:8080/api/social$profilePicUrl',
                                ),
                              )
                            else
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: theme.colorScheme.primary,
                                child: Text(
                                  fullName.isNotEmpty
                                      ? fullName[0].toUpperCase()
                                      : 'U',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fullName,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '@$username',
                                    style: theme.textTheme.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (!isOwnProfile)
                              SizedBox(
                                width: 100,
                                child: Builder(
                                  builder: (context) {
                                    final shouldCheckBackend = isPrivate &&
                                        !isFollowing &&
                                        !_requestedIds.contains(userId);
                                    return FutureBuilder<bool>(
                                      future: shouldCheckBackend
                                          ? ApiService.hasFollowRequest(userId)
                                          : Future.value(
                                              _requestedIds.contains(userId)),
                                      builder: (context, pendingSnap) {
                                        final isRequested =
                                            pendingSnap.data == true ||
                                                _requestedIds.contains(userId);
                                        final disabled =
                                            isPrivate && isRequested;
                                        return ElevatedButton(
                                          onPressed: disabled
                                              ? null
                                              : () => _toggleFollow(
                                                  userId, isFollowing,
                                                  isPrivate: isPrivate),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: isFollowing
                                                ? theme.scaffoldBackgroundColor
                                                : theme.colorScheme.primary,
                                            foregroundColor: isFollowing
                                                ? theme.colorScheme.primary
                                                : Colors.white,
                                            side: isFollowing
                                                ? BorderSide(
                                                    color: theme
                                                        .colorScheme.primary)
                                                : BorderSide.none,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 8),
                                          ),
                                          child: Text(
                                            isFollowing
                                                ? 'Unfollow'
                                                : (isPrivate
                                                    ? (isRequested
                                                        ? 'Requested'
                                                        : 'Request')
                                                    : 'Follow'),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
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
        ),
      ),
    );
  }
}
