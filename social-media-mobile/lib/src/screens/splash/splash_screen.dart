import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../components/app_logo.dart';
import '../../services/api_service.dart';
import '../../theme/colors.dart';
import '../../utils/animations.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AnimationDurations.fadeIn,
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();

    // Decide target up front to avoid showing auth screens when already logged in.
    // If session exists, pre-fetch latest profile to ensure fresh user data.
    Future<void>(() async {
      final hasSession = await ApiService.hasSession();
      String target = hasSession ? '/home' : '/get-started';
      
      // If session exists, pre-load profile to ensure fresh state
      if (hasSession) {
        try {
          final profile = await ApiService.getMyProfile();
          await ApiService.updateStoredProfile(
            username: profile['username'] as String?,
            fullName: profile['fullName'] as String?,
          );
          print('[SPLASH] Pre-loaded fresh profile: ${profile['username']}');
        } catch (e) {
          print('[SPLASH] Profile pre-fetch failed (continuing): $e');
          // Continue anyway; profile will load on Home or Profile screens
        }
      }
      
      // Keep a short splash pause to show the logo, then navigate and replace.
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      try {
        (GoRouter.of(context) as dynamic).pushReplacement(target);
      } catch (_) {
        try {
          GoRouter.of(context).go(target);
        } catch (_) {}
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
