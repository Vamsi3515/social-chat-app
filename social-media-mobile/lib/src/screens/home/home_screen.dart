import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../components/create_post_button.dart';
import '../../components/post_card.dart';
import '../../models/post.dart';
import '../../services/post_service.dart';
import '../../services/api_service.dart';
import '../../components/unread_badge.dart';
import '../../services/badge_prefs.dart';
import 'package:go_router/go_router.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
    int _notificationCount = 0;
    int _followerRequestCount = 0;

    @override
    void didChangeDependencies() {
      super.didChangeDependencies();
      _loadCounts();
    }

    Future<void> _loadCounts() async {
      try {
        // Fetch notifications and count only those newer than last visit
        final notifications = await ApiService.getNotifications(page: 0, size: 50);
        final lastNotifVisit = await BadgePrefs.getLastNotifVisit();
        int notifCount = 0;
        for (final n in notifications) {
          final createdAt = n['createdAt'];
          if (createdAt != null) {
            final dt = DateTime.tryParse(createdAt);
            if (dt != null && (lastNotifVisit == null || dt.isAfter(lastNotifVisit))) {
              notifCount++;
            }
          }
        }
        // Fetch pending follow requests newer than last visit
        final requests = await ApiService.getFollowRequests();
        final lastFollowReqVisit = await BadgePrefs.getLastFollowReqVisit();
        int followReqCount = 0;
        for (final r in requests) {
          final createdAt = r['createdAt'];
          if (createdAt != null) {
            final dt = DateTime.tryParse(createdAt);
            if (dt != null && (lastFollowReqVisit == null || dt.isAfter(lastFollowReqVisit))) {
              followReqCount++;
            }
          }
        }
        setState(() {
          _notificationCount = notifCount;
          _followerRequestCount = followReqCount;
        });
      } catch (e) {
        setState(() {
          _notificationCount = 0;
          _followerRequestCount = 0;
        });
      }
    }
  bool _hasTriggeredLoad = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Refresh posts when app comes to foreground
    if (state == AppLifecycleState.resumed && mounted) {
      print('[HOME] App resumed, checking for profile updates');
      ref.read(postProvider.notifier).loadPosts();
    }
  }

  @override
  Widget build(BuildContext context) {
    final postsAsync = ref.watch(postProvider);
    final theme = Theme.of(context);

    // Auto-load posts ONCE if cache is empty AND not already loading
    if (!_hasTriggeredLoad && postsAsync is AsyncData<List<Post>> && postsAsync.value.isEmpty) {
      _hasTriggeredLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        print('[HOME] Posts empty, scheduling load with 500ms delay');
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            print('[HOME] Loading posts after delay');
            ref.read(postProvider.notifier).loadPosts();
          }
        });
      });
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(68),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Text(
                  'SocialChat',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                // Search icon
                IconButton(
                  icon: const Icon(Icons.search, size: 28),
                  tooltip: 'Search',
                  onPressed: () async {
                    try {
                      final router = GoRouter.of(context);
                      await router.push('/search');
                    } catch (_) {
                      await Navigator.of(context).pushNamed('/search');
                    }
                  },
                ),
                const SizedBox(width: 8),
                // Notifications icon (bell) first, then followers icon (person_add)
                Stack(
                  alignment: Alignment.topRight,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.notifications, size: 28),
                      tooltip: 'Notifications',
                      onPressed: () async {
                        if (mounted) {
                          await BadgePrefs.setLastNotifVisit(DateTime.now());
                          try {
                            final router = GoRouter.of(context);
                            await router.push('/notifications');
                          } catch (_) {
                            await Navigator.of(context).pushNamed('/notifications');
                          }
                          if (mounted) {
                            setState(() {
                              _notificationCount = 0;
                            });
                          }
                        }
                      },
                    ),
                    if (_notificationCount > 0)
                      Positioned(
                        right: 2,
                        top: 2,
                        child: UnreadBadge(count: _notificationCount),
                      ),
                  ],
                ),
                const SizedBox(width: 8),
                Stack(
                  alignment: Alignment.topRight,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.person_add, size: 28),
                      tooltip: 'Followers',
                      onPressed: () async {
                        if (mounted) {
                          await BadgePrefs.setLastFollowReqVisit(DateTime.now());
                          try {
                            final router = GoRouter.of(context);
                            await router.push('/requests');
                          } catch (_) {
                            await Navigator.of(context).pushNamed('/followers');
                          }
                          if (mounted) {
                            setState(() {
                              _followerRequestCount = 0;
                            });
                          }
                        }
                      },
                    ),
                    if (_followerRequestCount > 0)
                      Positioned(
                        right: 2,
                        top: 2,
                        child: UnreadBadge(count: _followerRequestCount),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await ref.read(postProvider.notifier).loadPosts();
          },
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: const CreatePostButton(),
              ),
              Expanded(
                child: postsAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
                        const SizedBox(height: 16),
                        Text(
                          'Error loading posts',
                          style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          error.toString(),
                          style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => ref.read(postProvider.notifier).loadPosts(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  data: (posts) {
                    if (posts.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.post_add, size: 64, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text(
                              'No posts available',
                              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                            ),
                          ],
                        ),
                      );
                    }
                    return NotificationListener<OverscrollIndicatorNotification>(
                      onNotification: (overscroll) {
                        overscroll.disallowIndicator();
                        return true;
                      },
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 90),
                        itemCount: posts.length,
                        itemBuilder: (context, index) {
                          final post = posts[index];
                          return PostCard(post: post, index: index);
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
