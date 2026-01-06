import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/call_history.dart';
import '../../models/user_profile.dart';
import '../../services/call_api.dart';
import '../../services/api_service.dart';
import '../../services/chat_websocket_service.dart';
import '../../screens/call_screen.dart';
import '../../state/call_state_manager.dart';
import '../../services/call_signaling_service.dart';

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
  
  // Multi-select deletion state
  bool _selectionMode = false;
  Set<int> _selectedCallIds = {};

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _listenForCallUpdates();
  }

  void _loadInitialData() async {
    _myUserId = await ApiService.getUserId();
    if (mounted) {
      setState(() {
        _futureCallHistory = CallApi.fetchCallHistory();
      });
    }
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
          if (type == 'CALL_REJECT' || type == 'CALL_END' || type == 'CALL_ACCEPT' || type == 'CALL_HISTORY_UPDATED') {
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
      appBar: _selectionMode 
        ? AppBar(
            title: Text('${_selectedCallIds.length} selected'),
            backgroundColor: primary.withOpacity(0.1),
            actions: [
              if (_selectedCallIds.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete),
                  tooltip: 'Delete selected calls',
                  onPressed: _deleteSelectedCalls,
                ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: _exitSelectionMode,
              ),
            ],
          )
        : null,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_selectionMode) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                child: Text('Calls', style: TextStyle(color: primary, fontSize: 26, fontWeight: FontWeight.w800)),
              ),
              const Divider(height: 1),
            ],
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

    // Debug logging
    print('[CallsScreenV2] Call ID=${call.id} myUserId=$_myUserId callerId=${call.callerId} calleeId=${call.calleeId} status=${call.status} duration=${call.duration} isOutgoing=$isOutgoing isMissed=$isMissed isRejected=$isRejected');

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
                  '${_formatTimeAgo(call.createdAt)}',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(
                    color: isMissed ? Colors.red : null,
                  ),
                ),
              ),
            ],
          ),
          trailing: _selectionMode
            ? Checkbox(
                value: _selectedCallIds.contains(call.id),
                onChanged: (_) => _toggleSelection(call.id),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.call, size: 20),
                    color: theme.colorScheme.primary,
                    tooltip: 'Audio call',
                    onPressed: () => _startCall(context, otherUserId, false),
                  ),
                  IconButton(
                    icon: const Icon(Icons.videocam, size: 20),
                    color: theme.colorScheme.primary,
                    tooltip: 'Video call',
                    onPressed: () => _startCall(context, otherUserId, true),
                  ),
                ],
              ),
          onLongPress: () => _enterSelectionMode(call.id),
          onTap: _selectionMode ? () => _toggleSelection(call.id) : null,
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
      // Outgoing call (I initiated it) - ALL are green (answered, rejected, unanswered)
      return (Icons.north_east, Colors.green);
    } else {
      // Incoming call (They initiated it)
      if (isMissed) {
        // They called but I didn't answer - RED
        return (Icons.south_west, Colors.red);
      } else {
        // They called and I answered or rejected - BLUE/Normal
        return (Icons.south_west, const Color(0xFF2196F3)); // Material Blue
      }
    }
  }

  String _getStatusText(bool isOutgoing, bool isMissed, bool isRejected, CallHistory call) {
    // Status text removed - status is indicated by arrow icons and colors
    return '';
  }

  Future<UserProfile?> _getUserProfile(int? userId) async {
    if (userId == null) return null;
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
      // Reload user ID in case it changed
      _myUserId = await ApiService.getUserId();
      
      setState(() {
        _futureCallHistory = CallApi.fetchCallHistory();
      });
    }
  }

  void _startCall(BuildContext context, int? userId, bool video) {
    print('[CallsScreenV2] 📞 _startCall CLICKED video=$video toUserId=$userId myUserId=$_myUserId');
    if (userId == null || _myUserId == null) {
      print('[CallsScreenV2] ❌ userId or myUserId is null');
      return;
    }
    
    final callerId = _myUserId!;
    final channel = 'chat_${callerId}_$userId';
    print('[CallsScreenV2] 📞 channel=$channel callerId=$callerId');

    final cm = CallStateManager();
    print('[CallsScreenV2] 📞 current state=${cm.currentState}');
    
    // Only initiate an outgoing call if manager is currently idle.
    if (cm.currentState != CallState.idle) {
      print('[CallsScreenV2] ❌ NOT IN IDLE STATE, cannot start call');
      return;
    }

    final payload = {
      'fromUserId': callerId,
      'toUserId': userId,
      'channelName': channel,
      'isVideo': video,
    };
    print('[CallsScreenV2] 📞 payload=$payload');

    // Update state first, then send invite. Per rules: do NOT navigate or start Agora here.
    print('[CallsScreenV2] 📞 calling cm.setOutgoingCall()');
    cm.setOutgoingCall(payload);
    print('[CallsScreenV2] 📞 calling CallSignalingService().sendCallInvite()');
    CallSignalingService().sendCallInvite(fromUserId: callerId, toUserId: userId, channelName: channel, isVideo: video);
    print('[CallsScreenV2] ✅ sendCallInvite sent successfully');
    
    // Refresh call history after call is logged (for sender to see their own call immediately)
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        print('[CallsScreenV2] 🔄 Refreshing call history after outgoing call');
        _refresh();
      }
    });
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

  // Multi-select deletion methods
  void _enterSelectionMode(int callId) {
    setState(() {
      _selectionMode = true;
      _selectedCallIds = {callId};
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedCallIds.clear();
    });
  }

  void _toggleSelection(int callId) {
    setState(() {
      if (_selectedCallIds.contains(callId)) {
        _selectedCallIds.remove(callId);
        if (_selectedCallIds.isEmpty) {
          _selectionMode = false;
        }
      } else {
        _selectedCallIds.add(callId);
      }
    });
  }

  Future<void> _deleteSelectedCalls() async {
    print('[CallsScreenV2] 🗑️ DELETE: Selected IDs = $_selectedCallIds');
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete calls?'),
        content: Text('Delete ${_selectedCallIds.length} call(s) from your history?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      print('[CallsScreenV2] 🗑️ Confirmed deletion of ${_selectedCallIds.length} calls');
      
      // Delete each selected call
      for (final callId in _selectedCallIds) {
        print('[CallsScreenV2] 🗑️ Deleting call ID: $callId');
        final success = await CallApi.deleteCall(callId);
        if (!success) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to delete call $callId')),
            );
          }
        } else {
          print('[CallsScreenV2] ✅ Successfully deleted call ID: $callId');
        }
      }

      // Exit selection mode and refresh
      _exitSelectionMode();
      _refresh();
    }
  }
}
