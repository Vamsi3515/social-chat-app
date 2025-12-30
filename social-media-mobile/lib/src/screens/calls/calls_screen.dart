import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/call_history.dart';
import '../../models/user_profile.dart';
import '../../services/call_api.dart';
import '../../services/api_service.dart';
import '../../screens/call_screen.dart';
import '../../services/call_signaling_service.dart';

class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> with AutomaticKeepAliveClientMixin {
  late Future<List<CallHistory>> _futureCalls;
  final Map<int, UserProfile> _profileCache = {};
  int? _myUserId;

  @override
  void initState() {
    super.initState();
    _futureCalls = CallApi.fetchCallHistory();
    ApiService.getUserId().then((id) {
      setState(() {
        _myUserId = id;
      });
    });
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
                      final otherUserId = _myUserId == null
                          ? null
                          : (_myUserId == c.callerId ? c.calleeId : c.callerId);
                      return FutureBuilder<UserProfile?>(
                        future: _getUserProfile(otherUserId),
                        builder: (context, profileSnap) {
                          final profile = profileSnap.data;
                          final initials = profile?.fullName.isNotEmpty == true
                              ? _initials(profile!.fullName)
                              : (otherUserId?.toString().substring(0, 1) ?? '?');
                          final avatar = profile?.profilePictureUrl;
                          final name = profile?.fullName ?? 'User $otherUserId';
                          return ListTile(
                            leading: avatar != null && avatar.isNotEmpty
                                ? CircleAvatar(backgroundImage: NetworkImage(avatar))
                                : CircleAvatar(child: Text(initials)),
                            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${c.type == CallType.video ? 'Video' : 'Audio'} • ${_formatTimeAgo(c.createdAt)}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(Icons.call, color: theme.colorScheme.primary),
                                  tooltip: 'Audio call',
                                  onPressed: () => _startCall(context, otherUserId, false),
                                ),
                                IconButton(
                                  icon: Icon(Icons.videocam, color: theme.colorScheme.primary),
                                  tooltip: 'Video call',
                                  onPressed: () => _startCall(context, otherUserId, true),
                                ),
                              ],
                            ),
                            onTap: () {},
                          );
                        },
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


  String _initials(String name) {
    final parts = name.split(' ');
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Future<UserProfile?> _getUserProfile(int? userId) async {
    if (userId == null) return null;
    if (_profileCache.containsKey(userId)) return _profileCache[userId]!;
    try {
      final data = await ApiService.getUserProfile(userId);
      final profile = UserProfile.fromJson(data);
      _profileCache[userId] = profile;
      return profile;
    } catch (e) {
      return null;
    }
  }

  void _startCall(BuildContext context, int? userId, bool video) {
    if (userId == null || _myUserId == null) return;
    final callerId = _myUserId!;
    final channel = 'chat_${callerId}_$userId';

    // Send CALL_INVITE via signaling
    CallSignalingService().sendCallInvite(fromUserId: callerId, toUserId: userId, channelName: channel, isVideo: video);

    // Show outgoing waiting dialog and listen for accept/reject
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        // Listen once for accept/reject
        late final StreamSubscription acceptSub;
        late final StreamSubscription rejectSub;
        acceptSub = CallSignalingService().onAccept.listen((payload) {
          if (payload['channelName'] == channel) {
            acceptSub.cancel();
            rejectSub.cancel();
            Navigator.of(ctx).pop();
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => CallScreen(channelName: channel, otherUserId: userId, isVideo: video)));
          }
        });
        rejectSub = CallSignalingService().onReject.listen((payload) {
          if (payload['channelName'] == channel) {
            acceptSub.cancel();
            rejectSub.cancel();
            Navigator.of(ctx).pop();
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Call rejected')));
          }
        });
        return AlertDialog(
          title: const Text('Calling...'),
          content: Row(children: const [CircularProgressIndicator(), SizedBox(width: 12), Text('Waiting for response')]),
          actions: [
            TextButton(
              onPressed: () {
                acceptSub.cancel();
                rejectSub.cancel();
                CallSignalingService().sendCallEnd(fromUserId: callerId, toUserId: userId, channelName: channel);
                Navigator.of(ctx).pop();
              },
              child: const Text('Cancel'),
            )
          ],
        );
      },
    );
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
