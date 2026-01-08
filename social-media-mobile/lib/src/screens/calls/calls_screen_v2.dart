import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/call_history.dart';
import '../../models/user_profile.dart';
import '../../services/call_api.dart';
import '../../services/api_service.dart';
import '../../services/chat_websocket_service.dart';
import '../../screens/call_screen.dart';

/// New simplified CallsScreen that displays call history like WhatsApp
/// Status indicators:
/// - Outgoing call (green arrow up) - call initiated by user
/// - Incoming call (blue arrow down) - call received by user
/// - Missed call (red arrow down) - incoming call not answered
/// - Rejected call (gray arrow down) - incoming call rejected
class CallsScreenV2 extends StatefulWidget {
  const CallsScreenV2({super.key});

  @override
  State<CallsScreenV2> createState() => _CallsScreenV2State();
}

class _CallsScreenV2State extends State<CallsScreenV2> with AutomaticKeepAliveClientMixin {
  late Future<List<CallHistory>> _futureCallHistory;
  final Map<int, UserProfile> _profileCache = {};
  int? _myUserId;
  StreamSubscription? _callUpdateSubscription;

  @override
  void initState() {
    super.initState();
    // Initialize _futureCallHistory immediately (not waiting for getUserId)
    _futureCallHistory = CallApi.fetchCallHistory();
    _loadInitialData();
    _listenForCallUpdates();
  }

  void _loadInitialData() async {
    _myUserId = await ApiService.getUserId();
  }

  /// Listen for new or updated calls via WebSocket
  void _listenForCallUpdates() {
    try {
      final ws = ChatWebSocketService();
      
      // Subscribe to call updates
      ws.subscribeToNotifications((notification) {
        try {
          final type = notification['type'] as String? ?? '';
          
          // When a call is updated (rejected, ended, etc), refresh the list
          if (type == 'CALL_REJECT' || type == 'CALL_END' || type == 'CALL_ACCEPT') {
            print('[CallsScreenV2] 🔄 Received $type, refreshing call history');
            if (mounted) {
              Future.delayed(const Duration(milliseconds: 500), () {
                if (mounted) {
                  setState(() {
                    _futureCallHistory = CallApi.fetchCallHistory();
                  });
                }
              });
            }
          }
        } catch (e) {
          print('[CallsScreenV2] Error processing call update: $e');
        }
      });
    } catch (e) {
      print('[CallsScreenV2] Warning: Could not listen for call updates: $e');
    }
  }

  @override
  void dispose() {
    _callUpdateSubscription?.cancel();
    super.dispose();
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
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: FutureBuilder<List<CallHistory>>(
                  future: _futureCallHistory,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    } else if (snapshot.hasError) {
                      return Center(child: Text('Failed to load calls: ${snapshot.error}'));
                    } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return const Center(child: Text('No calls yet'));
                    }

                    final calls = snapshot.data!;
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: calls.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, indent: 70, endIndent: 12),
                      itemBuilder: (context, index) => _buildCallTile(context, calls[index], theme),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCallTile(BuildContext context, CallHistory call, ThemeData theme) {
    final otherUserId = _myUserId == null
        ? null
        : (_myUserId == call.callerId ? call.calleeId : call.callerId);
    
    final isOutgoing = _myUserId != null && _myUserId == call.callerId;
    final isMissed = call.status.toLowerCase() == 'initiated' || 
                     (call.status.toLowerCase() == 'ended' && call.duration == 0);
    final isRejected = call.status.toLowerCase() == 'rejected';

    return FutureBuilder<UserProfile?>(
      future: _getUserProfile(otherUserId),
      builder: (context, profileSnap) {
        final profile = profileSnap.data;
        final avatar = profile?.profilePictureUrl;
        final name = profile?.fullName ?? 'User $otherUserId';
        final initials = _getInitials(name);

        // Determine status icon and color
        final (statusIcon, statusColor) = _getStatusIconAndColor(isOutgoing, isMissed, isRejected, call, theme);
        final statusText = _getStatusText(isOutgoing, isMissed, isRejected, call);

        return ListTile(
          leading: _buildAvatar(avatar, initials),
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Row(
            children: [
              Icon(statusIcon, size: 14, color: statusColor),
              const SizedBox(width: 6),
              Icon(
                call.type == CallType.video ? Icons.videocam : Icons.call,
                size: 14,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$statusText • ${_formatTimeAgo(call.createdAt)}',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(
                    color: isMissed ? Colors.red : null,
                  ),
                ),
              ),
            ],
          ),
          trailing: IconButton(
            icon: Icon(Icons.call, color: theme.colorScheme.primary),
            onPressed: () => _startCall(context, otherUserId, false),
          ),
          onTap: () {},
        );
      },
    );
  }

  Widget _buildAvatar(String? avatarUrl, String initials) {
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      return CircleAvatar(backgroundImage: NetworkImage(avatarUrl));
    }
    return CircleAvatar(child: Text(initials));
  }

  (IconData, Color) _getStatusIconAndColor(
    bool isOutgoing,
    bool isMissed,
    bool isRejected,
    CallHistory call,
    ThemeData theme,
  ) {
    if (isOutgoing) {
      // Outgoing call
      return (Icons.north_east, Colors.green);
    } else {
      // Incoming call
      if (isMissed) {
        return (Icons.south_west, Colors.red); // Missed incoming call
      } else if (isRejected) {
        return (Icons.south_west, Colors.grey); // Rejected incoming call
      } else {
        return (Icons.south_west, Colors.blue); // Answered incoming call
      }
    }
  }

  String _getStatusText(bool isOutgoing, bool isMissed, bool isRejected, CallHistory call) {
    if (isOutgoing) {
      return call.type == CallType.video ? 'Outgoing video call' : 'Outgoing audio call';
    } else {
      if (isMissed) {
        return call.type == CallType.video ? 'Missed video call' : 'Missed audio call';
      } else if (isRejected) {
        return 'Rejected call';
      } else {
        final durationLabel = call.duration > 0 ? _formatDuration(Duration(seconds: call.duration)) : '';
        return 'Incoming ${call.type == CallType.video ? 'video call' : 'audio call'} $durationLabel'.trim();
      }
    }
  }

  Future<UserProfile?> _getUserProfile(int? userId) async {
    if (userId == null || userId <= 0) return null;
    if (_profileCache.containsKey(userId)) {
      return _profileCache[userId];
    }
    try {
      final data = await ApiService.getUserProfile(userId);
      final profile = UserProfile.fromJson(data);
      _profileCache[userId] = profile;
      return profile;
    } catch (e) {
      return null;
    }
  }

  Future<void> _refresh() async {
    if (mounted) {
      setState(() {
        _futureCallHistory = CallApi.fetchCallHistory();
      });
    }
  }

  void _startCall(BuildContext context, int? userId, bool video) {
    if (userId == null || _myUserId == null) return;

    // Navigate to call screen
    final callerId = _myUserId!;
    final channel = 'chat_${callerId}_$userId';

    context.push(
      '/call',
      extra: {
        'otherUserId': userId,
        'channelName': channel,
        'isVideo': video,
      },
    );
  }

  String _getInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  String _formatTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.inDays > 0) {
      if (diff.inDays == 1) return 'Yesterday';
      if (diff.inDays < 7) return '${diff.inDays}d ago';
      if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
      return '${(diff.inDays / 30).floor()}mo ago';
    }
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'Just now';
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }
}
