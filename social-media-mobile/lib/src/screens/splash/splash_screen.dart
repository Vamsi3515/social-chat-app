import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../components/app_logo.dart';
import '../../services/api_service.dart';
import '../../state/app_state_manager.dart';
import '../../theme/colors.dart';
import '../../utils/animations.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600), // Faster fade-in
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();

    // Decide target up front to avoid showing auth screens when already logged in.
    // If session exists, validate it by fetching profile from server.
    Future<void>(() async {
      final hasSession = await ApiService.hasSession();
      
      bool isValidSession = false;
      
      // If session exists, validate it by fetching profile
      if (hasSession) {
        try {
          print('[SPLASH] Found local session, validating with server...');
          final profile = await ApiService.getMyProfile();
          await ApiService.updateStoredProfile(
            username: profile['username'] as String?,
            fullName: profile['fullName'] as String?,
          );
          print('[SPLASH] ✅ Session valid - User: ${profile['username']}');
          isValidSession = true;
        } catch (e) {
          print('[SPLASH] ❌ Session validation failed: $e');
          print('[SPLASH] Clearing invalid session and requiring login');
          // Token is invalid/expired - clear it
          await ApiService.clearSession();
          isValidSession = false;
        }
      }
      
      // Short delay to show logo while background init runs
      await Future.delayed(const Duration(milliseconds: 1200));
      if (!mounted) return;
      
      // Use AppStateManager instead of GoRouter
      final stateManager = ref.read(appStateProvider.notifier);
      if (isValidSession) {
        stateManager.goToAuthenticated();
      } else {
        stateManager.goToGetStarted();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: _fade,
            child: const AppLogo(size: 120),
          ),
        ),
      ),
    );
  }
}
