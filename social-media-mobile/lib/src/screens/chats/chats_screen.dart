import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/message.dart';
import '../../services/api_service.dart';
import '../../services/chat_websocket_service.dart';
import 'package:provider/provider.dart';
import '../../state/chat_store.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';
import '../../database/local_chat_repository.dart';
// Call invite handling moved to global CallOverlayManager; imports removed

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late Future<List<Conversation>> _conversationsFuture;
  List<Conversation> _conversations = [];
  List<Conversation> _filteredConversations = [];
  int _currentUserId = 0;
  // Invite subscription removed — handled globally by CallOverlayManager
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = false;
  bool _selectionMode = false;
  final Set<int> _selectedUserIds = {};
  late ChatWebSocketService _webSocketService;
  Timer? _timestampRefreshTimer;
  
  // 🔴 PERFORMANCE FIX: Track last known conversation user IDs to avoid reloading on just typing
  Set<int> _lastKnownConversationUserIds = {};
  Map<int, String?> _lastMessageContentByUser = {};

  @override
  void initState() {
    super.initState();
    _webSocketService = ChatWebSocketService();
    _conversationsFuture = _loadConversations();
    _initProfile();
    _searchController.addListener(_filterConversations);
    
    // Listen for ChatStore changes (new messages arriving)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final chatStore = Provider.of<ChatStore>(context, listen: false);
        chatStore.addListener(_onChatStoreChanged);
      } catch (_) {}
    });
    
    // ✅ NEW: Listen for WebSocket reconnection and auto-load conversations
    // When user was offline and reconnects, they should see new messages immediately
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _webSocketService.addConnectionListener(_onWebSocketConnectionChanged);
    });
    
    // Listen for new conversation notifications
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _webSocketService.subscribeToNotifications(_handleNotification);
    });

    // ✅ NEW: Refresh timestamps every minute so they stay accurate (just now → 1m → 2m, etc)
    _timestampRefreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {
          // Trigger rebuild to recalculate timeAgo for all conversations
        });
      }
    });
  }

  void _onChatStoreChanged() {
    // When ChatStore changes (new message OR typing indicator), check if we need to reload
    if (!mounted) return;
    
    try {
      final chatStore = Provider.of<ChatStore>(context, listen: false);
      bool needsUpdate = false;
      
      // Get all users that have messages in ChatStore
      final allMessagesMap = chatStore.allConversations;
      final currentUserIds = allMessagesMap.keys.toSet();
      
      // 🔴 OPTIMIZATION: Only reload if conversation list structure changed
      // Don't reload on every typing indicator change - only on NEW conversations or ACTUAL messages
      
      // Check if there are NEW users (new conversations)
      final newUserIds = currentUserIds.difference(_lastKnownConversationUserIds);
      if (newUserIds.isNotEmpty) {
        print('[ChatsScreen] 🔴 NEW CONVERSATION DETECTED from userIds: $newUserIds');
        print('[ChatsScreen] 🔴 Reloading conversations to add new chats...');
        needsUpdate = true;
      }
      
      // Check if any ACTUAL MESSAGE content changed (not just typing)
      if (!needsUpdate) {
        for (final userId in currentUserIds) {
          final messages = allMessagesMap[userId];
          if (messages != null && messages.isNotEmpty) {
            final lastMsg = messages.last;
            final lastKnownContent = _lastMessageContentByUser[userId];
            
            // Only update if message content actually changed (not just typing status)
            if (lastKnownContent != lastMsg.content) {
              print('[ChatsScreen] ✅ NEW MESSAGE from userId=$userId');
              needsUpdate = true;
              break;
            }
          }
        }
      }
      
      // Only reload if there's actual structural change, not just typing
      if (needsUpdate && mounted) {
        print('[ChatsScreen] ⏰ Reloading conversations due to new message/conversation...');
        
        // Update tracking before reloading
        _lastKnownConversationUserIds = currentUserIds;
        for (final userId in currentUserIds) {
          final messages = allMessagesMap[userId];
          if (messages != null && messages.isNotEmpty) {
            _lastMessageContentByUser[userId] = messages.last.content;
          }
        }
        
        // 🔴 FIX: Load new conversations WITHOUT reassigning _conversationsFuture
        // This prevents re-showing loader when new messages arrive
        // The FutureBuilder stays in "done" state; only the list data updates
        _loadConversations().then((newConversations) {
          if (mounted) {
            setState(() {
              _conversations = newConversations;
              _filteredConversations = newConversations;
              
              // Update tracking after reloading
              _lastKnownConversationUserIds = newConversations.map((c) => c.userId).toSet();
              for (final conv in newConversations) {
                _lastMessageContentByUser[conv.userId] = conv.lastMessage;
              }
            });
          }
        });
      } else {
        // Even if we don't reload, update the tracking for next comparison
        _lastKnownConversationUserIds = currentUserIds;
        for (final userId in currentUserIds) {
          final messages = allMessagesMap[userId];
          if (messages != null && messages.isNotEmpty) {
            _lastMessageContentByUser[userId] = messages.last.content;
          }
        }
      }
    } catch (e) {
      if (mounted) {
        print('[ChatsScreen] Error in _onChatStoreChanged: $e');
      }
    }
  }

  /// ✅ NEW: Called when WebSocket connection status changes
  /// When user reconnects after being offline, auto-load conversations
  /// This ensures they see any new messages that arrived while offline
  void _onWebSocketConnectionChanged(bool isConnected) {
    if (!mounted) return;
    
    if (isConnected) {
      print('[ChatsScreen] 🟢 WebSocket CONNECTED - auto-loading conversations');
      // Reload conversations from server to get any new messages while offline
      if (mounted) {
        setState(() {
          _conversationsFuture = _loadConversations();
        });
      }
    } else {
      print('[ChatsScreen] 🔴 WebSocket DISCONNECTED');
    }
  }

  void _handleNotification(Map<String, dynamic> notification) {
    final type = notification['type'] as String? ?? '';
    
    if (type == 'new_conversation' || type == 'new_message') {
      final senderId = notification['senderId'] as int? ?? notification['userId'] as int? ?? 0;
      if (senderId > 0) {
        print('[ChatsScreen] ✅ New conversation detected from user $senderId - refreshing...');
        // Instantly reload conversations to add the new chat
        // This triggers without user needing to restart app
        if (mounted) {
          setState(() {
            _conversationsFuture = _loadConversations();
          });
        }
      }
    }
  }

  Future<void> _initProfile() async {
    try {
      final chatStore = Provider.of<ChatStore>(context, listen: false);
      final profile = await ApiService.getMyProfile();
      _currentUserId = profile['userId'] as int? ?? 0;
      // inform ChatStore of current user if provider exists
      try {
        if (_currentUserId != 0) chatStore.setCurrentUserId(_currentUserId);
      } catch (_) {}
    } catch (e) {
      print('[ChatsScreen] failed to load profile: $e');
    }
  }

  Future<List<Conversation>> _loadConversations() async {
    try {
      // ✅ NEW: Try to load from API, fall back to SQLite if offline
      try {
        final conversations = await ApiService.getConversations();

        // Seed unread cache from backend so badges survive app restarts.
        try {
          final chatStore = Provider.of<ChatStore>(context, listen: false);
          for (final conv in conversations) {
            chatStore.updateUnreadCountCache(conv.userId, conv.unreadCount);
          }
        } catch (e) {
          print('[ChatsScreen] ⚠️ Failed seeding unread cache from API: $e');
        }
        
        // ✅ NEW: Save conversations to SQLite for offline access
        try {
          for (final conv in conversations) {
            final repo = LocalChatRepository();
            await repo.upsertConversation(
              SQLiteConversation(
                chatId: conv.userId,
                otherUserId: conv.userId,
                otherUserName: conv.fullName,
                otherUserProfilePic: conv.profilePictureUrl,
                lastMessage: conv.lastMessage,
                lastMessageTime: conv.lastMessageTime?.millisecondsSinceEpoch,
                unreadCount: conv.unreadCount,
              ),
            );
          }
          print('[ChatsScreen] 💾 Saved ${conversations.length} conversations to SQLite');
        } catch (e) {
          print('[ChatsScreen] ⚠️ Failed to save conversations to SQLite: $e (non-blocking)');
        }
        
        // 🔴 FIX: Only call setState if widget is still mounted
        if (mounted) {
          setState(() {
            _conversations = conversations;
            _filteredConversations = conversations;
            
            // 🔴 OPTIMIZATION: Update tracking after loading conversations
            // This prevents unnecessary reloads on typing indicators
            _lastKnownConversationUserIds = conversations.map((c) => c.userId).toSet();
            for (final conv in conversations) {
              _lastMessageContentByUser[conv.userId] = conv.lastMessage;
            }
          });
        }
        
        return conversations;
      } catch (apiError) {
        print('[ChatsScreen] 🔄 API load failed: $apiError, trying SQLite...');
        
        // Fall back to loading from SQLite when offline
        final repo = LocalChatRepository();
        final sqliteConversations = await repo.loadAllConversations();
        
        if (sqliteConversations.isEmpty) {
          print('[ChatsScreen] ❌ SQLite also empty - no cached data available');
          throw Exception('No offline data available. Network error: $apiError');
        }
        
        print('[ChatsScreen] ✅ Loaded ${sqliteConversations.length} conversations from SQLite');
        
        // Convert SQLite conversations to Conversation objects
        List<Conversation> offlineConversations = [];
        for (final conv in sqliteConversations) {
          offlineConversations.add(
            Conversation(
              userId: conv.otherUserId,
              username: conv.otherUserId.toString(),
              fullName: conv.otherUserName ?? 'Unknown',
              profilePictureUrl: conv.otherUserProfilePic,
              lastMessage: conv.lastMessage ?? '[Offline - No recent message]',
              lastMessageTime: conv.lastMessageTime != null 
                ? DateTime.fromMillisecondsSinceEpoch(conv.lastMessageTime!)
                : null,
              unreadCount: conv.unreadCount,
              isOnline: false, // Can't determine online status offline
            ),
          );
        }
        
        if (mounted) {
          setState(() {
            _conversations = offlineConversations;
            _filteredConversations = offlineConversations;
            _lastKnownConversationUserIds = offlineConversations.map((c) => c.userId).toSet();
            for (final conv in offlineConversations) {
              _lastMessageContentByUser[conv.userId] = conv.lastMessage;
            }
          });

          // Seed unread cache from SQLite-backed conversations as well.
          try {
            final chatStore = Provider.of<ChatStore>(context, listen: false);
            for (final conv in offlineConversations) {
              chatStore.updateUnreadCountCache(conv.userId, conv.unreadCount);
            }
          } catch (e) {
            print('[ChatsScreen] ⚠️ Failed seeding unread cache from SQLite: $e');
          }
          
          // Show offline indicator
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('📵 Offline Mode'),
              duration: const Duration(seconds: 3),
              backgroundColor: Colors.orange[700],
            ),
          );
        }
        
        return offlineConversations;
      }
    } catch (e) {
      print('[ChatsScreen] ❌ Error loading conversations: $e');
      rethrow;
    }
  }

  void _filterConversations() {
    setState(() {
      if (_searchController.text.isEmpty) {
        _filteredConversations = _conversations;
      } else {
        _filteredConversations = _conversations
            .where((c) => c.fullName
                .toLowerCase()
                .contains(_searchController.text.toLowerCase()))
            .toList();
      }
    });
  }

  void _toggleSelection(Conversation c) {
    setState(() {
      _selectionMode = true;
      if (_selectedUserIds.contains(c.userId)) {
        _selectedUserIds.remove(c.userId);
      } else {
        _selectedUserIds.add(c.userId);
      }
      if (_selectedUserIds.isEmpty) {
        _selectionMode = false;
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectionMode = false;
      _selectedUserIds.clear();
    });
  }

  Future<void> _deleteSelected() async {
    if (_selectedUserIds.isEmpty) return;
    // 🔴 FIX: Only call setState if widget is still mounted
    if (mounted) {
      setState(() => _isLoading = true);
    }
    try {
      for (final uid in _selectedUserIds.toList()) {
        await ApiService.deleteConversation(uid);
        _conversations.removeWhere((c) => c.userId == uid);
      }
      _filteredConversations = _conversations;
      _clearSelection();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $e')),
        );
      }
    } finally {
      // 🔴 FIX: Only call setState if widget is still mounted
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _timestampRefreshTimer?.cancel();  // ✅ Cancel timestamp refresh timer
    try {
      final chatStore = Provider.of<ChatStore>(context, listen: false);
      chatStore.removeListener(_onChatStoreChanged);
    } catch (_) {}
    _webSocketService.unsubscribeFromNotifications(_handleNotification);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final primary = Colors.green;
    
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const NewChatScreen()),
          ).then((_) {
            // Refresh conversations when returning from new chat
            // Add mounted check to prevent setState after dispose
            if (mounted) {
              setState(() {
                _conversationsFuture = _loadConversations();
              });
            }
          });
        },
        backgroundColor: Colors.green,
        child: const Icon(Icons.message, color: Colors.white),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Chats', style: TextStyle(color: primary, fontSize: 26, fontWeight: FontWeight.w800)),
                  if (_selectionMode)
                    Row(children: [
                      Text('${_selectedUserIds.length}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 12),
                      IconButton(
                        tooltip: 'Delete selected',
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: _isLoading ? null : _deleteSelected,
                      ),
                      IconButton(
                        tooltip: 'Cancel',
                        icon: const Icon(Icons.close, color: Colors.grey),
                        onPressed: _clearSelection,
                      ),
                    ]),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search chats...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: theme.cardColor,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
            Expanded(
              child: Consumer<ChatStore>(
                builder: (context, chatStore, _) {
                  return FutureBuilder<List<Conversation>>(
                    future: _conversationsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      if (snapshot.hasError) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.wifi_off, size: 64, color: Colors.grey[400]),
                              const SizedBox(height: 16),
                              Text(
                                '📵 Offline Mode',
                                style: TextStyle(
                                  color: Colors.grey[700],
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Unable to load conversations.\nCheck your network connection.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.grey[600], fontSize: 14),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _conversationsFuture = _loadConversations();
                                  });
                                },
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        );
                      }
                      if (_filteredConversations.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.message, size: 64, color: Colors.grey[400]),
                              const SizedBox(height: 16),
                              Text(
                                _searchController.text.isEmpty 
                                  ? 'No conversations yet'
                                  : 'No conversations found',
                                style: TextStyle(color: Colors.grey[600], fontSize: 16),
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: _filteredConversations.length,
                        itemBuilder: (context, index) {
                          final conv = _filteredConversations[index];
                          // Use ChatStore for live values (unread, online, last message)
                          return Consumer<ChatStore>(builder: (context, chatStore, child) {
                            final otherId = conv.userId;
                            final unread = chatStore.unreadCountForConversation(otherId);
                            final online = chatStore.isUserOnline(otherId);
                            // Debug: Log online status for each conversation
                            print('[ChatsScreen] 🔍 Consumer rebuild: userId=$otherId online=$online unread=$unread');
                            final msgs = chatStore.messagesForUser(otherId);
                            final lastMsg = msgs.isNotEmpty ? msgs.last : null;
                            final lastPreview = lastMsg?.content ?? conv.lastMessagePreview;
                            final timeAgo = lastMsg != null ? lastMsg.timeAgo : conv.timeAgo;

                            return ConversationListItem(
                              conversation: conv,
                              selectionMode: _selectionMode,
                              selected: _selectedUserIds.contains(conv.userId),
                              unreadCount: unread,
                              isOnline: online,
                              lastMessagePreview: lastPreview,
                              timeAgo: timeAgo,
                              onTap: () {
                                if (_selectionMode) {
                                  _toggleSelection(conv);
                                } else {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => ChatDetailScreen(
                                        conversation: conv,
                                      ),
                                    ),
                                  ).then((_) {
                                    // Refresh conversations after returning from chat
                                    // Add mounted check to prevent setState after dispose
                                    if (mounted) {
                                      setState(() {
                                        _conversationsFuture = _loadConversations();
                                      });
                                    }
                                  });
                                }
                              },
                              onLongPress: () => _toggleSelection(conv),
                            );
                          });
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
}

class ConversationListItem extends StatelessWidget {
  final Conversation conversation;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool selected;
  final int unreadCount;
  final bool isOnline;
  final String lastMessagePreview;
  final String timeAgo;

  const ConversationListItem({
    super.key,
    required this.conversation,
    required this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
    this.unreadCount = 0,
    this.isOnline = false,
    this.lastMessagePreview = '',
    this.timeAgo = '',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            // Avatar with online indicator
            Stack(
              children: [
                if (selectionMode)
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: selected ? Colors.green.withValues(alpha: 0.2) : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? Colors.green : Colors.grey.shade300),
                    ),
                    child: Icon(
                      selected ? Icons.check : Icons.radio_button_unchecked,
                      color: selected ? Colors.green : Colors.grey,
                    ),
                  )
                else
                if (conversation.profilePictureUrl != null && conversation.profilePictureUrl!.isNotEmpty)
                  CircleAvatar(
                    radius: 28,
                    backgroundImage: NetworkImage(conversation.profilePictureUrl!),
                  )
                else
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: theme.colorScheme.primary,
                    child: Text(
                      conversation.fullName.isNotEmpty
                          ? conversation.fullName[0].toUpperCase()
                          : 'U',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                // Online indicator (driven by ChatStore)
                if (isOnline)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.green,
                        border: Border.all(color: theme.scaffoldBackgroundColor, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            // Message content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        conversation.fullName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        timeAgo.isNotEmpty ? timeAgo : conversation.timeAgo,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          lastMessagePreview.isNotEmpty ? lastMessagePreview : conversation.lastMessagePreview,
                          style: theme.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (unreadCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            unreadCount.toString(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    }

