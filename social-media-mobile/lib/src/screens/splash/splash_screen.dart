import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../components/app_logo.dart';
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

    // After the splash duration navigate to Get Started page.
    Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        try {
          // replace splash so back doesn't return to it
          (GoRouter.of(context) as dynamic).pushReplacement('/get-started');
        } catch (_) {
          try {
            GoRouter.of(context).go('/get-started');
          } catch (_) {}
        }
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
