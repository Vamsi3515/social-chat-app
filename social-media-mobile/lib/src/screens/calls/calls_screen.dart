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
import '../../utils/timestamp_parser.dart';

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
  Timer? _autoRefreshTimer;
  StreamSubscription? _historySub;

  @override
  void initState() {
    super.initState();
    // 1. Initial load from Local DB (Fast)
    _futureCalls = CallApi.getLocalCallHistory();
    _refresh(); // 2. Background sync from Network

    ApiService.getUserId().then((id) {
      setState(() {
        _myUserId = id;
      });
    });
    // Listen for call state changes to refresh when call ends
    CallStateManager().addListener(_onCallStateChanged);
    
    // Listen for incoming call updates via WebSocket
    _listenForCallUpdates();
  }

  /// Listen for call updates via WebSocket/notifications
  void _listenForCallUpdates() {
    try {
      // Subscribe to call history updates (sent by other user or server)
      _historySub = CallSignalingService().onCallHistoryUpdated.listen((_) {
        print('[CallsScreen] 🔄 Received CALL_HISTORY_UPDATED signal - refreshing...');
        if (mounted) _refresh();
      });
    } catch (e) {
      print('[CallsScreen] Warning: Could not set up call update listener: $e');
    }
  }

  void _onCallStateChanged() {
    final state = CallStateManager().currentState;
    // When call ends, refresh the call history
    if (state == CallState.ended && mounted) {
      Future.delayed(const Duration(milliseconds: 1000), () {
        if (mounted) {
          print('[CallsScreen] 🔄 fast-forward refresh after call ended');
          _refresh();
        }
      });
    }
  }

  @override
  void dispose() {
    CallStateManager().removeListener(_onCallStateChanged);
    _historySub?.cancel();
    _autoRefreshTimer?.cancel();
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
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                       // Only show loader if we have NO data (first load empty DB)
                       return const Center(child: CircularProgressIndicator());
                    } else if (snapshot.hasError) {
                      return Center(child: Text('Failed to load call history'));
                    } 
                    
                    final rawCalls = snapshot.data ?? [];
                    if (rawCalls.isEmpty && snapshot.connectionState == ConnectionState.done) {
                       return const Center(child: Text('No calls yet'));
                    }

                    // --- FILTERING & DEDUPLICATION LOGIC ---
                    
                    if (_myUserId == null) {
                       // Show cached data while loading user id if possible, else loader
                       if (rawCalls.isEmpty) return const Center(child: Text('Loading user...'));
                    }
                    
                    // Filter: Remove self-calls if myUserId is known
                    final filtered = _myUserId == null 
                        ? rawCalls 
                        : rawCalls.where((c) => !(c.initiatorId == _myUserId && c.receiverId == _myUserId)).toList();

                    // Deduplicate by call id (keep only the latest per id)
                    final Map<int, CallHistory> uniqueCalls = {};
                    for (final call in filtered) {
                      uniqueCalls[call.id] = call;
                    }
                    final calls = uniqueCalls.values.toList()
                      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
                    // --- END FILTERING & DEDUPLICATION ---
                    
                    if (calls.isEmpty && snapshot.connectionState == ConnectionState.done) {
                        return const Center(child: Text('No calls yet'));
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: calls.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, indent: 12, endIndent: 12),
                      itemBuilder: (context, index) {
                        final callHistory = calls[index];
                        // Determine the other user ID based on initiator/receiver
                        final isOutgoing = _myUserId == callHistory.initiatorId;
                        final otherUserId = isOutgoing ? callHistory.receiverId : callHistory.initiatorId;

                        // Determine if call was missed
                        final isMissed = _myUserId != null && callHistory.isMissedBy(_myUserId!);
                        
                        print('[CallsScreen] Call id=${callHistory.id}, myId=$_myUserId, initiator=${callHistory.initiatorId}, receiver=${callHistory.receiverId}, status=${callHistory.status}');
                        print('[CallsScreen] → isOutgoing=$isOutgoing, isMissed=$isMissed, other=$otherUserId');

                        return FutureBuilder<UserProfile?>(
                          future: _getUserProfile(otherUserId),
                          builder: (context, profileSnap) {
                            final profile = profileSnap.data;
                            
                            // Get actual username and fallback safely
                            String displayName;
                            if (profile != null && profile.fullName.isNotEmpty) {
                              displayName = profile.fullName;
                            } else {
                              displayName = 'Unknown User';
                            }
                            
                            final initials = profile?.fullName.isNotEmpty == true
                                ? _initials(profile!.fullName)
                                : 'U';
                            final avatar = profile?.profilePictureUrl;
                            
                            // WhatsApp-style color coding:
                            // 🔴 RED: Missed incoming calls (receiver + declined/initiated)
                            // 🔵 BLUE: Received calls (receiver + accepted)
                            // 🟢 GREEN: All outgoing calls
                            Color directionColor;
                            IconData directionIcon;
                            
                            if (isOutgoing) {
                              // Outgoing call: always green
                              directionColor = Colors.green;
                              directionIcon = Icons.call_made; // ↗ arrow
                            } else {
                              // Incoming call
                              if (isMissed) {
                                directionColor = Colors.red;
                                directionIcon = Icons.call_received; // ↙ arrow
                              } else {
                                directionColor = Colors.blue;
                                directionIcon = Icons.call_received; // ↙ arrow
                              }
                            }
                            
                            // Call type icon (at end of card)
                            final callTypeIcon = callHistory.type == CallType.video 
                              ? Icons.videocam 
                              : Icons.phone;
                            
                            // WhatsApp-style timestamp
                            final timestamp = TimestampParser.formatWhatsAppStyle(callHistory.createdAt);
                            
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                leading: avatar != null && avatar.isNotEmpty
                                    ? CircleAvatar(
                                        backgroundImage: NetworkImage(avatar),
                                        radius: 24,
                                      )
                                    : CircleAvatar(
                                        child: Text(initials, style: const TextStyle(fontWeight: FontWeight.w600)),
                                        radius: 24,
                                      ),
                                title: Text(
                                  displayName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                    color: isMissed ? Colors.red : null,
                                  ),
                                ),
                                subtitle: Row(
                                  children: [
                                    // Direction arrow with color
                                    Icon(directionIcon, size: 16, color: directionColor),
                                    const SizedBox(width: 8),
                                    // Call type icon (audio/video)
                                    Icon(
                                      callTypeIcon,
                                      size: 16,
                                      color: isMissed ? Colors.red.shade600 : Colors.grey[600],
                                    ),
                                    const SizedBox(width: 8),
                                    // Timestamp only
                                    Text(
                                      timestamp,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isMissed ? Colors.red.shade600 : Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Audio call button
                                    IconButton(
                                      icon: Icon(Icons.phone, size: 22, color: Colors.green),
                                      onPressed: () => _startCall(context, otherUserId, false),
                                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                      padding: EdgeInsets.zero,
                                    ),
                                    // Video call button
                                    IconButton(
                                      icon: Icon(Icons.videocam, size: 22, color: Colors.green),
                                      onPressed: () => _startCall(context, otherUserId, true),
                                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ],
                                ),
                              ),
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

  Future<UserProfile?> _getUserProfile(int userId) async {
    if (userId <= 0) return null;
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

  void _startCall(BuildContext context, int userId, bool video) {
    print('[CallsScreen] 📞 _startCall CLICKED video=$video toUserId=$userId myUserId=$_myUserId');
    if (userId <= 0 || _myUserId == null) {
      print('[CallsScreen] ❌ userId or myUserId is invalid');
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
}
