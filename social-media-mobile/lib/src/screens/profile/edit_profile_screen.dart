import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../components/custom_text_field.dart';
import '../../theme/colors.dart';
import '../../services/api_service.dart';

class EditProfileScreen extends StatefulWidget {
  final String currentFullName;
  final String currentUsername;
  final String? currentBio;
  
  const EditProfileScreen({
    super.key,
    required this.currentFullName,
    required this.currentUsername,
    this.currentBio,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _bioCtrl;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _fullNameCtrl = TextEditingController(text: widget.currentFullName);
    _usernameCtrl = TextEditingController(text: widget.currentUsername);
    _bioCtrl = TextEditingController(text: widget.currentBio ?? '');
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final snack = ScaffoldMessenger.of(context);
    if (_fullNameCtrl.text.trim().isEmpty) {
      snack.showSnackBar(const SnackBar(content: Text('Full name is required')));
      return;
    }
    
    if (_usernameCtrl.text.trim().isEmpty) {
      snack.showSnackBar(const SnackBar(content: Text('Username is required')));
      return;
    }

    setState(() => _isLoading = true);
    
    try {
      final updatedProfile = await ApiService.updateMyProfile(
        username: _usernameCtrl.text.trim(),
        fullName: _fullNameCtrl.text.trim(),
        bio: _bioCtrl.text.trim().isEmpty ? null : _bioCtrl.text.trim(),
      );
      
      // Update cached profile info
      await ApiService.updateStoredProfile(
        username: updatedProfile['username'],
        fullName: updatedProfile['fullName'],
      );
      
      if (mounted) {
        setState(() => _isLoading = false);
        snack.showSnackBar(const SnackBar(content: Text('Profile updated successfully')));
        Navigator.of(context).pop({
          'fullName': _fullNameCtrl.text.trim(),
          'username': _usernameCtrl.text.trim(),
          'bio': _bioCtrl.text.trim(),
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        final errorMsg = e.toString().replaceFirst('Exception: ', '');
        snack.showSnackBar(SnackBar(content: Text('Failed to update: $errorMsg')));
      }
    }  }

  @override
  Widget build(BuildContext context) {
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
                    icon: Icon(Icons.close, color: theme.iconTheme.color),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Center(
                      child: Text('Edit Profile', style: TextStyle(color: primary, fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  TextButton(
                    onPressed: _isLoading ? null : _saveProfile,
                    child: Text('Save', style: TextStyle(color: primary, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile Photo
                    Center(
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 54,
                            backgroundColor: primary,
                            child: Text(
                              _getInitials(_fullNameCtrl.text),
                              style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              decoration: BoxDecoration(
                                color: theme.cardColor,
                                shape: BoxShape.circle,
                                border: Border.all(color: theme.scaffoldBackgroundColor, width: 2),
                              ),
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: primary,
                                child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    
                    // Full Name
                    Text('Full Name', style: TextStyle(color: Colors.grey[400], fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    CustomTextField(
                      controller: _fullNameCtrl,
                      hintText: 'Enter your full name',
                    ),
                    const SizedBox(height: 20),
                    
                    // Username
                    Text('Username', style: TextStyle(color: Colors.grey[400], fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    CustomTextField(
                      controller: _usernameCtrl,
                      hintText: 'Enter your username',
                    ),
                    const SizedBox(height: 20),
                    
                    // Bio
                    Text('Bio', style: TextStyle(color: Colors.grey[400], fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _bioCtrl,
                      maxLines: 3,
                      maxLength: 150,
                      decoration: InputDecoration(
                        hintText: 'Write something about yourself...',
                        hintStyle: TextStyle(color: Colors.grey[600]),
                        filled: true,
                        fillColor: theme.cardColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.all(16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }
}
