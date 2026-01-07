import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/user_search.dart';
import '../../components/search_row.dart';
import '../../services/api_service.dart';
import '../../state/app_state_manager.dart';
import '../../utils/search_utils.dart';

import '../user_profile_screen.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _controller = TextEditingController();
  List<UserSearch> _searchResults = [];
  List<String> _recentSearches = [];
  bool _isLoading = false;
  Timer? _debounce;
  String _lastQuery = '';

  @override
  @override
  void initState() {
    super.initState();
    _loadRecent();
    _controller.addListener(_onChange);
  }

  Future<void> _loadRecent() async {
    final recent = await SearchUtils.loadRecentSearches();
    setState(() => _recentSearches = recent);
  }

  void _onChange() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final q = _controller.text.trim();
      if (q.isEmpty) {
        setState(() => _searchResults = []);
        return;
      }
      _performSearch(q);
    });
  }

  Future<void> _performSearch(String query) async {
    if (query == _lastQuery) return;
    setState(() {
      _isLoading = true;
      _lastQuery = query;
    });
    try {
      final results = await ApiService.searchUsers(query);
      setState(() {
        _searchResults = results
            .map((u) => UserSearch(
                  userId: u['userId'] ?? 0,
                  username: u['username'] ?? '',
                  fullName: u['fullName'] ?? '',
                ))
            .toList();
      });
    } catch (e) {
      setState(() => _searchResults = []);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Search failed: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChange);
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _onSearchSubmit(String query) async {
    if (query.trim().isEmpty) return;
    await SearchUtils.addRecentSearch(query.trim());
    await _loadRecent();
    _performSearch(query.trim());
  }

  Future<void> _clearRecentSearches() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Recent Searches'),
        content:
            const Text('Are you sure you want to clear your search history?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Clear', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirmed == true) {
      await SearchUtils.clearRecentSearches();
      await _loadRecent();
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final showResults = _controller.text.trim().isNotEmpty;

    void _handleBack() {
      ref.read(appStateProvider.notifier).closeModal();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _handleBack,
                      icon:
                          Icon(Icons.arrow_back, color: theme.iconTheme.color),
                      tooltip: 'Back',
                    ),
                    Expanded(
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        child: TextField(
                          controller: _controller,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: theme.cardColor,
                            hintText: 'Search users...',
                            prefixIcon: Icon(Icons.search,
                                color: theme.iconTheme.color?.withValues(alpha: 0.8)),
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(30),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          style: TextStyle(
                              color: theme.textTheme.bodyMedium?.color),
                          textInputAction: TextInputAction.search,
                          onSubmitted: _onSearchSubmit,
                        ),
                      ),
                    ),
                    if (_recentSearches.isNotEmpty && !showResults)
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.redAccent),
                        tooltip: 'Clear recent searches',
                        onPressed: _clearRecentSearches,
                      ),
                  ],
                ),
              ),
              if (!showResults) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Recent Searches',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _recentSearches.isEmpty
                      ? Center(
                          child: Text('No recent searches',
                              style: theme.textTheme.bodyMedium))
                      : ListView.separated(
                          padding: const EdgeInsets.only(bottom: 80, top: 4),
                          itemBuilder: (c, i) {
                            final q = _recentSearches[i];
                            return ListTile(
                              leading: const Icon(Icons.history),
                              title: Text(q),
                              onTap: () {
                                _controller.text = q;
                                _onSearchSubmit(q);
                              },
                            );
                          },
                          separatorBuilder: (c, i) => const Divider(height: 1),
                          itemCount: _recentSearches.length,
                        ),
                ),
              ] else ...[
                if (_isLoading) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: _searchResults.isEmpty
                      ? Center(
                          child: Text('No users found',
                              style: theme.textTheme.bodyMedium))
                      : ListView.separated(
                          padding: const EdgeInsets.only(bottom: 80, top: 4),
                          itemBuilder: (c, i) {
                            final u = _searchResults[i];
                            return _AnimatedListItem(
                              delay: Duration(milliseconds: 50 * i),
                              child: SearchRow(
                                user: u,
                                onTap: () async {
                                  try {
                                    final router = Navigator.of(context);
                                    await router.push(
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            UserProfileScreen(userId: u.userId),
                                      ),
                                    );
                                  } catch (_) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content:
                                              Text('Failed to open profile')),
                                    );
                                  }
                                },
                              ),
                            );
                          },
                          separatorBuilder: (c, i) => const Divider(height: 1),
                          itemCount: _searchResults.length,
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedListItem extends StatefulWidget {
  final Widget child;
  final Duration delay;

  const _AnimatedListItem({required this.child, this.delay = Duration.zero});

  @override
  State<_AnimatedListItem> createState() => _AnimatedListItemState();
}

class _AnimatedListItemState extends State<_AnimatedListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 300));
  late final Animation<Offset> _offset =
      Tween(begin: const Offset(0, 0.04), end: Offset.zero)
          .animate(CurvedAnimation(parent: _ctl, curve: Curves.easeOut));
  late final Animation<double> _opacity =
      CurvedAnimation(parent: _ctl, curve: Curves.easeOut);

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _ctl.forward();
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}
