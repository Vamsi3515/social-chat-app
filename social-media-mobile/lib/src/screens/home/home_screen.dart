import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../components/create_post_button.dart';
import '../../components/post_card.dart';
import '../../models/post.dart';
import '../../services/post_service.dart';
import '../../services/api_service.dart';
import '../../components/unread_badge.dart';
import '../../services/badge_prefs.dart';
import '../../services/notification_service.dart';
import '../../state/app_state_manager.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
    int _followerRequestCount = 0;

    @override
    void didChangeDependencies() {
      super.didChangeDependencies();
      _loadCounts();
    }

    Future<void> _loadCounts() async {
      try {
        // 🔴 FIX: Notifications now come from NotificationService singleton
        // No need to load from API - NotificationService handles real-time updates
        // Just load follower requests separately
        await _loadFollowerRequests();
      } catch (e) {
        print('[HomeScreen] Error loading counts: $e');
        if (mounted) {
          setState(() {
            _followerRequestCount = 0;
          });
        }
      }
    }
  bool _hasTriggeredLoad = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // 🔴 FIX: Listen to NotificationService singleton for real-time updates
    // When notifications arrive, also refresh follower request count
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final notificationService = NotificationService();
        notificationService.addListener(_onNotificationsChanged);
      } catch (e) {
        print('[HomeScreen] Error adding notification listener: $e');
      }
    });
  }

  /// Called when NotificationService changes (new notifications or follower requests)
  /// Called when NotificationService changes (new notifications arrive)
  void _onNotificationsChanged() {
    if (mounted) {
      // Reload follower requests to keep badge in sync when notifications arrive
      _loadFollowerRequests();
      
      // Force rebuild to show updated notification badge from singleton
      setState(() {
        // Trigger rebuild - notification count comes from NotificationService singleton
      });
    }
  }

  /// Load only follower request count (used as listener callback)
  Future<void> _loadFollowerRequests() async {
    try {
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
      if (mounted) {
        setState(() {
          _followerRequestCount = followReqCount;
        });
      }
    } catch (e) {
      print('[HomeScreen] Error loading follower requests: $e');
      if (mounted) {
        setState(() {
          _followerRequestCount = 0;
        });
      }
    }
  }

  @override
  void dispose() {
    // 🔴 FIX: Remove notification listener when widget is disposed
    try {
      final notificationService = NotificationService();
      notificationService.removeListener(_onNotificationsChanged);
    } catch (e) {
      // Ignore errors during dispose
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 🔴 FIX: Disable automatic refresh on app lifecycle
    // Posts should only refresh on manual pull-to-refresh, not when:
    // - Opening settings/notifications (lifecycle pause)
    // - Toggling bluetooth/internet (lifecycle pause)
    // - Opening system dialogs (lifecycle pause)
    // Users can manually pull-to-refresh if they want new posts
    //
    // OLD BEHAVIOR: Auto-refresh after 3+ seconds in background
    // NEW BEHAVIOR: Never auto-refresh, only on manual pull-to-refresh
  }

  @override
  Widget build(BuildContext context) {
    final postsAsync = ref.watch(postProvider);
    final theme = Theme.of(context);

    // Auto-load posts ONCE if cache is empty AND not already loading
    if (!_hasTriggeredLoad && postsAsync is AsyncData<List<Post>> && postsAsync.value.isEmpty) {
      _hasTriggeredLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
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
                  onPressed: () {
                    ref.read(appStateProvider.notifier).openModal(ModalScreen.search);
                  },
                ),
                const SizedBox(width: 8),
                // Notifications icon (bell) - gets unread count from NotificationService singleton
                Builder(
                  builder: (context) {
                    // Get current notification count from singleton
                    final notificationService = NotificationService();
                    final notifCount = notificationService.unreadCount;
                    
                    return Stack(
                      alignment: Alignment.topRight,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.notifications, size: 28),
                          tooltip: 'Notifications',
                          onPressed: () async {
                            if (mounted) {
                              await BadgePrefs.setLastNotifVisit(DateTime.now());
                              ref.read(appStateProvider.notifier).openModal(ModalScreen.notifications);
                              // 🔴 FIX: Mark notifications as read via NotificationService
                              notificationService.markAsRead();
                            }
                          },
                        ),
                        if (notifCount > 0)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: UnreadBadge(count: notifCount),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(width: 8),
                // Followers icon - loads follower request count (attempt real-time or reload on app resume)
                Stack(
                  alignment: Alignment.topRight,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.person_add, size: 28),
                      tooltip: 'Followers',
                      onPressed: () async {
                        if (mounted) {
                          await BadgePrefs.setLastFollowReqVisit(DateTime.now());
                          ref.read(appStateProvider.notifier).openModal(ModalScreen.followers);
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
                        key: const PageStorageKey<String>('home_feed_list'),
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
