import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as provider;
import 'navigation/root_navigator_key.dart';
import 'state/call_state_manager.dart';
import 'screens/calls/incoming_call_screen.dart';
import 'screens/calls/calling_loader_screen.dart';
import 'screens/calls/call_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_provider.dart';
import 'routes/app_router.dart';

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    // Use provider.Consumer to listen to global CallStateManager and show call UI
    return provider.Consumer<CallStateManager>(
      builder: (context, cm, _) {
        // Schedule navigation changes after build frame to avoid modifying navigator during build
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final nav = rootNavigatorKey.currentState;
          if (nav == null) return;

          final state = cm.currentState;
          final payload = cm.activeCallPayload ?? <String, dynamic>{};

          // Helper to remove existing call route if any
          void _popIfCallShown() {
            try {
              if (nav.canPop()) nav.pop();
            } catch (_) {}
          }

          if (state == CallState.incomingRinging) {
            // Show incoming screen (full screen)
            _popIfCallShown();
            try {
              nav.push(MaterialPageRoute(builder: (_) => IncomingCallScreen(payload: payload), settings: const RouteSettings(name: 'incoming_call')));
            } catch (_) {}
          } else if (state == CallState.outgoingCalling) {
            _popIfCallShown();
            try {
              nav.push(MaterialPageRoute(builder: (_) => CallingLoaderScreen(payload: payload), settings: const RouteSettings(name: 'calling_loader')));
            } catch (_) {}
          } else if (state == CallState.inCall) {
            _popIfCallShown();
            try {
              final otherUserId = (payload['fromUserId'] ?? payload['toUserId']) as int? ?? 0;
              final isVideo = payload['isVideo'] as bool? ?? true;
              nav.push(MaterialPageRoute(builder: (_) => CallScreen(userId: otherUserId, video: isVideo), settings: const RouteSettings(name: 'in_call')));
            } catch (_) {}
          } else if (state == CallState.ended) {
            // Dismiss any call UI
            _popIfCallShown();
            // Reset state to idle after UI is dismissed
            try {
              cm.reset();
            } catch (_) {}
          }
        });

        return MaterialApp.router(
      title: 'Social Chat App',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: AppRouter.router,
      // Animate theme transitions for a smooth toggle
      builder: (context, child) {
        final themeData = themeMode == ThemeMode.dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        return AnimatedTheme(
          data: themeData,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOut,
          child: child ?? const SizedBox.shrink(),
        );
      },
        );
      },
    );
  }
}
