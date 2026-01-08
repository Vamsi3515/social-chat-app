import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/message.dart';
import '../../services/api_service.dart';
import '../../services/chat_websocket_service.dart';
import 'package:provider/provider.dart';
import '../../state/chat_store.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';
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
    // When ChatStore changes (new message arrives), update conversation previews
    // Extract latest message data from ChatStore for each conversation
    if (_conversations.isEmpty || !mounted) return;
    
    try {
      final chatStore = Provider.of<ChatStore>(context, listen: false);
      bool needsUpdate = false;
      
      for (int i = 0; i < _conversations.length; i++) {
        final conv = _conversations[i];
        final messages = chatStore.messagesForUser(conv.userId);
        if (messages.isNotEmpty) {
          final lastMsg = messages.last;
          // Update conversation if last message changed
          if (lastMsg.content != conv.lastMessage) {
            needsUpdate = true;
            break;
          }
        }
      }
      
      if (needsUpdate && mounted) {
        // Trigger rebuild to show updated previews
        setState(() {});
      }
    } catch (e) {
      // Silently ignore errors when widget is unmounting
      if (mounted) {
        print('[ChatsScreen] Error updating from ChatStore: $e');
      }
    }
  }

  void _handleNotification(Map<String, dynamic> notification) {
    final type = notification['type'] as String? ?? '';
    
    if (type == 'new_conversation') {
      final userId = notification['userId'] as int? ?? 0;
      if (userId > 0) {
        print('[ChatsScreen] Received new conversation notification for user $userId');
        // Refresh conversations to show the new chat
        setState(() {
          _conversationsFuture = _loadConversations();
        });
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
      final conversations = await ApiService.getConversations();
      setState(() {
        _conversations = conversations;
        _filteredConversations = conversations;
      });
      
      // TODO: When backend endpoint ready, use contact-based subscription
      // For now, broadcast approach is active - optimize after backend implementation
      // final contactIds = conversations.map((c) => c.userId).toList();
      // _webSocketService.subscribeToContactsPresence(contactIds);
      
      return conversations;
    } catch (e) {
      print('Error loading conversations: $e');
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
    setState(() => _isLoading = true);
    try {
      for (final uid in _selectedUserIds.toList()) {
        await ApiService.deleteConversation(uid);
        _conversations.removeWhere((c) => c.userId == uid);
      }
      _filteredConversations = _conversations;
      _clearSelection();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    } finally {
      setState(() => _isLoading = false);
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
            setState(() {
              _conversationsFuture = _loadConversations();
            });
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
                              Text('Error: ${snapshot.error}'),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _conversationsFuture = _loadConversations();
                                  });
                                },
                                child: const Text('Retry'),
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
                                    setState(() {
                                      _conversationsFuture = _loadConversations();
                                    });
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

