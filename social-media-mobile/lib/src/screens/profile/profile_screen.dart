import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static const int _mockPostCount = 9;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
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

            // Avatar, name and bio
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18.0),
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      CircleAvatar(
                        radius: 54,
                        backgroundColor: theme.colorScheme.primary,
                        child: Text('AJ', style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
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
                  const SizedBox(height: 12),
                  Text('Alex Johnson', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('Living life to the fullest ✨', style: TextStyle(color: Colors.grey[600])),
                  const SizedBox(height: 18),

                  // Stats row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildStat('127', 'Posts'),
                      _buildStat('1.2K', 'Followers'),
                      _buildStat('346', 'Following'),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),

            // Grid of posts
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18.0),
                child: GridView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 24),
                  itemCount: _mockPostCount,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 1,
                  ),
                  itemBuilder: (context, index) {
                    return _buildPostTile(index);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStat(String value, String label) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: const TextStyle(color: Colors.green, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
      ],
    );
  }

  Widget _buildPostTile(int idx) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Colors.green.shade400, Colors.green.shade700]),
        ),
      ),
    );
  }
}
