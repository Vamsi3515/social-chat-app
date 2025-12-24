import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';

class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  bool isPrivate = false;
  bool showActivityStatus = true;
  bool showReadReceipts = true;
  int? _currentUserId;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadCurrentUserId() async {
    try {
      final profile = await ApiService.getMyProfile();
      _currentUserId = profile['userId'] as int? ?? profile['id'] as int?;
    } catch (e) {
      print('Error loading current user ID: $e');
    }
  }

  Future<void> _loadSettings() async {
    await _loadCurrentUserId();
    if (_currentUserId == null) return;

    try {
      // Fetch actual privacy settings from backend (source of truth)
      final profile = await ApiService.getMyProfile();
      final backendIsPrivate = profile['isPrivate'] as bool? ?? false;
      final backendShowReadReceipts = profile['showReadReceipts'] as bool? ?? true;
      final backendShowActivityStatus = profile['showActivityStatus'] as bool? ?? true;
      
      setState(() {
        isPrivate = backendIsPrivate;
        showReadReceipts = backendShowReadReceipts;
        showActivityStatus = backendShowActivityStatus;
      });
      
      // Update local cache to match backend
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isPrivate_$_currentUserId', backendIsPrivate);
      await prefs.setBool('showReadReceipts_$_currentUserId', backendShowReadReceipts);
      await prefs.setBool('showActivityStatus_$_currentUserId', backendShowActivityStatus);
    } catch (e) {
      print('Error loading privacy settings: $e');
      // Fallback to local storage if backend fails
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        isPrivate = prefs.getBool('isPrivate_$_currentUserId') ?? false;
        showActivityStatus = prefs.getBool('showActivityStatus_$_currentUserId') ?? true;
        showReadReceipts = prefs.getBool('showReadReceipts_$_currentUserId') ?? true;
      });
    }
  }

  Future<void> _saveSettings() async {
    if (_currentUserId == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isPrivate_$_currentUserId', isPrivate);
    await prefs.setBool('showActivityStatus_$_currentUserId', showActivityStatus);
    await prefs.setBool('showReadReceipts_$_currentUserId', showReadReceipts);
  }


  Future<void> _onPrivateChanged(bool value) async {
    if (value && !isPrivate) {
      // Show confirmation dialog
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Switch to Private Account?'),
          content: const Text(
            'When you make your account private, only people you approve can see your posts and followers. Existing followers won\'t be affected.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
              ),
              child: const Text('Yes, Make Private'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    // Update backend with the new privacy setting
    try {
      await ApiService.updateMyProfile(isPrivate: value);
      setState(() => isPrivate = value);
      await _saveSettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(value ? 'Account is now private' : 'Account is now public'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating privacy settings: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _onActivityStatusChanged(bool value) async {
    try {
      setState(() => showActivityStatus = value);
      await _saveSettings();
      // Also save to backend
      await ApiService.updateMyProfile(showActivityStatus: value);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Activity status setting updated'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating activity status: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _onReadReceiptsChanged(bool value) async {
    try {
      setState(() => showReadReceipts = value);
      await _saveSettings();
      // Also save to backend
      await ApiService.updateMyProfile(showReadReceipts: value);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Read receipts setting updated'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating read receipts: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Settings')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Private Account'),
            subtitle: const Text('Only approved followers can see your posts'),
            value: isPrivate,
            onChanged: _onPrivateChanged,
          ),
          SwitchListTile(
            title: const Text('Show Activity Status'),
            subtitle: const Text('Allow others to see when you are active'),
            value: showActivityStatus,
            onChanged: _onActivityStatusChanged,
          ),
          SwitchListTile(
            title: const Text('Show Read Receipts'),
            subtitle: const Text('Allow others to see when you have read their messages'),
            value: showReadReceipts,
            onChanged: _onReadReceiptsChanged,
          ),
          ListTile(
            leading: const Icon(Icons.group),
            title: const Text('Close Friends'),
            subtitle: const Text('Manage your close friends list'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const CloseFriendsScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.block),
            title: const Text('Blocked Users'),
            subtitle: const Text('Manage your blocked users'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const BlockedUsersScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class CloseFriendsScreen extends StatelessWidget {
  const CloseFriendsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _CloseFriendsManager();
  }
}

class _CloseFriendsManager extends StatefulWidget {
  const _CloseFriendsManager();

  @override
  State<_CloseFriendsManager> createState() => _CloseFriendsManagerState();
}

class _CloseFriendsManagerState extends State<_CloseFriendsManager> {
  List<String> _closeFriends = [];
  final TextEditingController _controller = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadCloseFriends();
  }

  Future<void> _loadCloseFriends() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _closeFriends = prefs.getStringList('closeFriends') ?? [];
      _loading = false;
    });
  }

  Future<void> _saveCloseFriends() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('closeFriends', _closeFriends);
  }

  void _addFriend(String username) {
    if (username.isEmpty || _closeFriends.contains(username)) return;
    setState(() {
      _closeFriends.add(username);
      _controller.clear();
    });
    _saveCloseFriends();
  }

  void _removeFriend(String username) {
    setState(() {
      _closeFriends.remove(username);
    });
    _saveCloseFriends();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Close Friends')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          decoration: const InputDecoration(
                            labelText: 'Add by username',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: _addFriend,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => _addFriend(_controller.text.trim()),
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: _closeFriends.isEmpty
                      ? const Center(child: Text('No close friends yet.'))
                      : ListView.builder(
                          itemCount: _closeFriends.length,
                          itemBuilder: (context, i) {
                            final username = _closeFriends[i];
                            return ListTile(
                              leading: const Icon(Icons.person),
                              title: Text(username),
                              trailing: IconButton(
                                icon: const Icon(Icons.remove_circle, color: Colors.red),
                                onPressed: () => _removeFriend(username),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

class BlockedUsersScreen extends StatelessWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _BlockedUsersManager();
  }
}

class _BlockedUsersManager extends StatefulWidget {
  const _BlockedUsersManager();

  @override
  State<_BlockedUsersManager> createState() => _BlockedUsersManagerState();
}

class _BlockedUsersManagerState extends State<_BlockedUsersManager> {
  List<String> _blockedUsers = [];
  final TextEditingController _controller = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBlockedUsers();
  }

  Future<void> _loadBlockedUsers() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _blockedUsers = prefs.getStringList('blockedUsers') ?? [];
      _loading = false;
    });
  }

  Future<void> _saveBlockedUsers() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('blockedUsers', _blockedUsers);
  }

  void _addBlockedUser(String username) {
    if (username.isEmpty || _blockedUsers.contains(username)) return;
    setState(() {
      _blockedUsers.add(username);
      _controller.clear();
    });
    _saveBlockedUsers();
  }

  void _removeBlockedUser(String username) {
    setState(() {
      _blockedUsers.remove(username);
    });
    _saveBlockedUsers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked Users')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          decoration: const InputDecoration(
                            labelText: 'Block by username',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: _addBlockedUser,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => _addBlockedUser(_controller.text.trim()),
                        child: const Text('Block'),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: _blockedUsers.isEmpty
                      ? const Center(child: Text('No blocked users.'))
                      : ListView.builder(
                          itemCount: _blockedUsers.length,
                          itemBuilder: (context, i) {
                            final username = _blockedUsers[i];
                            return ListTile(
                              leading: const Icon(Icons.person_off),
                              title: Text(username),
                              trailing: IconButton(
                                icon: const Icon(Icons.remove_circle, color: Colors.red),
                                onPressed: () => _removeBlockedUser(username),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
