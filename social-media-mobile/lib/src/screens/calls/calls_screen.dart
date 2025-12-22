import 'package:flutter/material.dart';
import '../../components/call_list_item.dart';
import '../../models/call_history.dart';
import '../../services/call_api.dart';

class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> with AutomaticKeepAliveClientMixin {
  late Future<List<CallHistory>> _futureCalls;

  @override
  void initState() {
    super.initState();
    _futureCalls = CallApi.fetchCallHistory();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Text('Calls', style: TextStyle(color: primary, fontSize: 26, fontWeight: FontWeight.w800)),
            ),
            const Divider(height: 1),
            Expanded(
              child: FutureBuilder<List<CallHistory>>(
                future: _futureCalls,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  } else if (snapshot.hasError) {
                    return Center(child: Text('Failed to load call history'));
                  } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Center(child: Text('No calls yet'));
                  }
                  final calls = snapshot.data!;
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: calls.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, indent: 12, endIndent: 12),
                    itemBuilder: (context, index) {
                      final c = calls[index];
                      // You may want to map CallHistory to CallModel or update CallListItem to accept CallHistory
                      return ListTile(
                        leading: CircleAvatar(child: Text(_initials(c.callerId.toString()))),
                        title: Text('Call with user ${c.calleeId == c.callerId ? c.initiatorId : c.calleeId}'),
                        subtitle: Text('${c.type == CallType.video ? 'Video' : 'Audio'} • ${_formatTimeAgo(c.createdAt)}'),
                        trailing: Icon(c.type == CallType.video ? Icons.videocam : Icons.call, color: theme.colorScheme.primary),
                        onTap: () {},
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
  }

  String _initials(String id) {
    // Placeholder: you may want to fetch/display user info
    return id.isNotEmpty ? id[0] : '?';
  }

  String _formatTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.inDays > 0) return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
    if (diff.inHours > 0) return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes} min ago';
    return 'Just now';
  }
}
