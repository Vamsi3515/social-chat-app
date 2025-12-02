import 'dart:async';

import 'package:flutter/material.dart';
import '../../models/user_search.dart';
import '../../components/search_row.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with AutomaticKeepAliveClientMixin {
  final TextEditingController _controller = TextEditingController();
  final List<UserSearch> _items = List.from(mockUsers);
  List<UserSearch> _filtered = [];
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _filtered = List.from(_items);
    _controller.addListener(_onChange);
  }

  void _onChange() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () {
      final q = _controller.text.trim().toLowerCase();
      setState(() {
        if (q.isEmpty) _filtered = List.from(_items);
        else _filtered = _items.where((u) => u.username.toLowerCase().contains(q) || u.fullName.toLowerCase().contains(q)).toList();
      });
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onChange);
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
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
                          prefixIcon: Icon(Icons.search, color: theme.iconTheme.color?.withOpacity(0.8)),
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                        ),
                        style: TextStyle(color: theme.textTheme.bodyMedium?.color),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Align(alignment: Alignment.centerLeft, child: Text('Recent Searches', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 80, top: 4),
                itemBuilder: (c, i) {
                  final u = _filtered[i];
                  return _AnimatedListItem(
                    delay: Duration(milliseconds: 50 * i),
                    child: SearchRow(
                      user: u,
                      onTap: () {
                        // placeholder behavior
                        // Semantic label and ripple already provided by SearchRow
                        debugPrint('Open profile: ${u.username}');
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Open profile: ${u.username}')));
                      },
                    ),
                  );
                },
                separatorBuilder: (c, i) => const Divider(height: 1),
                itemCount: _filtered.length,
              ),
            ),
          ],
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

class _AnimatedListItemState extends State<_AnimatedListItem> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  late final Animation<Offset> _offset = Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(CurvedAnimation(parent: _ctl, curve: Curves.easeOut));
  late final Animation<double> _opacity = CurvedAnimation(parent: _ctl, curve: Curves.easeOut);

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
