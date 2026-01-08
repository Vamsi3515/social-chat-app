import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/call_history.dart';
import '../../models/user_profile.dart';
import '../../services/call_api.dart';
import '../../services/api_service.dart';
import '../../screens/call_screen.dart';
import '../../services/call_signaling_service.dart';
import '../../state/call_state_manager.dart';

class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> with AutomaticKeepAliveClientMixin {
  late Future<List<CallHistory>> _futureCalls;
  final Map<int, UserProfile> _profileCache = {};
  int? _myUserId;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _futureCalls = CallApi.fetchCallHistory();
    ApiService.getUserId().then((id) {
      setState(() {
        _myUserId = id;
      });
    });
    // Listen for call state changes to refresh when call ends
    CallStateManager().addListener(_onCallStateChanged);
  }

  void _onCallStateChanged() {
    final state = CallStateManager().currentState;
    // When call ends, refresh the call history
    if (state == CallState.ended && mounted) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          _refresh();
        }
      });
    }
  }

  @override
  void dispose() {
    CallStateManager().removeListener(_onCallStateChanged);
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
                  future: _futureCalls,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting || _loading) {
                      return const Center(child: CircularProgressIndicator());
                    } else if (snapshot.hasError) {
                      return Center(child: Text('Failed to load call history'));
                    } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return const Center(child: Text('No calls yet'));
                    }
                    final calls = snapshot.data!;
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: calls.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, indent: 12, endIndent: 12),
                      itemBuilder: (context, index) {
                        final c = calls[index];
                        // Extract other user ID - use calleeId/callerId, or parse from channel if needed
                        int? otherUserId;
                        if (_myUserId != null) {
                          if (_myUserId == c.callerId && c.calleeId > 0) {
                            otherUserId = c.calleeId;
                          } else if (_myUserId != c.callerId && c.callerId > 0) {
                            otherUserId = c.callerId;
                          } else {
                            // Fallback: parse from channel name (format: chat_caller_callee)
                            try {
                              final parts = c.channel.split('_');
                              if (parts.length >= 3) {
                                final id1 = int.tryParse(parts[1]) ?? 0;
                                final id2 = int.tryParse(parts[2]) ?? 0;
                                otherUserId = (id1 == _myUserId) ? id2 : id1;
                              }
                            } catch (e) {
                              print('[CallsScreen] Failed to parse channel: ${c.channel}');
                            }
                          }
                        }
                        final isOutgoing = _myUserId != null && _myUserId == c.callerId;
                        // A call is missed if: status is not 'ended' OR duration is 0
                        final isMissed = (c.status.toLowerCase() != 'ended') || (c.duration == 0);
                        final typeIcon = c.type == CallType.video ? Icons.videocam : Icons.call;
                        final dirIcon = isOutgoing ? Icons.call_made : Icons.call_received;
                        final dirColor = isMissed ? Colors.red : (isOutgoing ? Colors.green : Colors.blue);

                        return FutureBuilder<UserProfile?>(
                          future: _getUserProfile(otherUserId),
                          builder: (context, profileSnap) {
                            final profile = profileSnap.data;
                            final initials = profile?.fullName.isNotEmpty == true
                                ? _initials(profile!.fullName)
                                : (otherUserId?.toString().substring(0, 1) ?? '?');
                            final avatar = profile?.profilePictureUrl;
                            final name = profile?.fullName ?? profile?.username ?? 'User $otherUserId';
                            
                            // Determine call status and label
                            String statusLabel;
                            if (isMissed) {
                              statusLabel = 'Missed ${c.type == CallType.video ? 'video' : 'audio'} call';
                            } else if (c.duration > 0) {
                              final durationText = _formatDuration(Duration(seconds: c.duration));
                              statusLabel = '${c.type == CallType.video ? 'Video' : 'Audio'} call • $durationText';
                            } else {
                              statusLabel = '${c.type == CallType.video ? 'Video' : 'Audio'} call';
                            }
                            
                            return ListTile(
                              leading: avatar != null && avatar.isNotEmpty
                                  ? CircleAvatar(backgroundImage: NetworkImage(avatar))
                                  : CircleAvatar(child: Text(initials)),
                              title: Text(name, style: TextStyle(fontWeight: FontWeight.w700, color: isMissed ? Colors.red : null)),
                              subtitle: Row(
                                children: [
                                  Icon(dirIcon, size: 16, color: dirColor),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '$statusLabel • ${_formatTimeAgo(c.createdAt)}',
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: TextStyle(color: isMissed ? Colors.red.shade700 : null),
                                    ),
                                  ),
                                ],
                              ),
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
    if (userId == null || userId <= 0) return null;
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

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final data = CallApi.fetchCallHistory();
    setState(() {
      _futureCalls = data;
      _loading = false;
    });
    await data;
  }

  void _startCall(BuildContext context, int? userId, bool video) {
    print('[CallsScreen] 📞 _startCall CLICKED video=$video toUserId=$userId myUserId=$_myUserId');
    if (userId == null || _myUserId == null) {
      print('[CallsScreen] ❌ userId or myUserId is null');
      return;
    }
    final callerId = _myUserId!;
    final channel = 'chat_${callerId}_$userId';
    print('[CallsScreen] 📞 channel=$channel callerId=$callerId');

    final cm = CallStateManager();
    print('[CallsScreen] 📞 current state=${cm.currentState}');
    // Only initiate an outgoing call if manager is currently idle.
    if (cm.currentState != CallState.idle) {
      print('[CallsScreen] ❌ NOT IN IDLE STATE, cannot start call');
      return;
    }

    final payload = {
      'fromUserId': callerId,
      'toUserId': userId,
      'channelName': channel,
      'isVideo': video,
    };
    print('[CallsScreen] 📞 payload=$payload');

    // Update state first, then send invite. Per rules: do NOT navigate or start Agora here.
    print('[CallsScreen] 📞 calling cm.setOutgoingCall()');
    cm.setOutgoingCall(payload);
    print('[CallsScreen] 📞 calling CallSignalingService().sendCallInvite()');
    CallSignalingService().sendCallInvite(fromUserId: callerId, toUserId: userId, channelName: channel, isVideo: video);
    print('[CallsScreen] ✅ sendCallInvite sent successfully');
  }

  String _formatTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.inDays > 0) return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
    if (diff.inHours > 0) return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes} min ago';
    return 'Just now';
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s'; min
  }
}
