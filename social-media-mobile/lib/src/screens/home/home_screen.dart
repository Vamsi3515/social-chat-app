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
    int _notificationCount = 0;
    int _followerRequestCount = 0;
    DateTime? _lastPausedTime;
    bool _wasInBackground = false;

    @override
    void didChangeDependencies() {
      super.didChangeDependencies();
      _loadCounts();
    }

    Future<void> _loadCounts() async {
      try {
        // 🔴 FIX: Notifications now come from NotificationService 
        // Get initial count from NotificationService (which has loaded from API)
        final notificationService = NotificationService();
        final initialNotifCount = notificationService.unreadCount;
        
        // Load follower requests separately
        await _loadFollowerRequests();
        
        if (mounted) {
          setState(() {
            _notificationCount = initialNotifCount;
          });
        }
      } catch (e) {
        print('[HomeScreen] Error loading counts: $e');
        if (mounted) {
          setState(() {
            _notificationCount = 0;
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
    
    // 🔴 FIX: Listen to NotificationService for real-time updates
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
  void _onNotificationsChanged() {
    if (mounted) {
      // Update notification count from the service
      final notificationService = NotificationService();
      setState(() {
        _notificationCount = notificationService.unreadCount;
      });
      // Also reload follower requests to keep badge in sync
      _loadFollowerRequests();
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
    // Track when app goes to background
    if (state == AppLifecycleState.paused) {
      _lastPausedTime = DateTime.now();
      _wasInBackground = true;
    }
    
    // Only refresh if app was truly in background for more than 3 seconds
    // This prevents refresh when just opening notification shade
    if (state == AppLifecycleState.resumed && mounted && _wasInBackground) {
      if (_lastPausedTime != null) {
        final duration = DateTime.now().difference(_lastPausedTime!);
        // Only reload if app was in background for more than 3 seconds
        if (duration.inSeconds > 3) {
          ref.read(postProvider.notifier).loadPosts();
        }
      }
      _wasInBackground = false;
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
                // Notifications icon (bell) - now updates in real-time from NotificationService
                Stack(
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
                          final notificationService = NotificationService();
                          notificationService.markAsRead();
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
