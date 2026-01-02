import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as provider;
import 'navigation/root_navigator_key.dart';
import 'state/call_state_manager.dart';
import 'state/app_state_manager.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/get_started/get_started_screen.dart';
import 'screens/login/login_screen.dart';
import 'screens/signup/signup_screen.dart';
import 'screens/main_app.dart';
import 'screens/calls/incoming_call_screen.dart';
import 'screens/calls/calling_loader_screen.dart';
import 'screens/calls/call_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_provider.dart';

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final appNav = ref.watch(appStateProvider);
    
    return provider.Consumer<CallStateManager>(
      builder: (context, callManager, _) {
        // Schedule navigation changes after build frame to avoid modifying navigator during build
        WidgetsBinding.instance.addPostFrameCallback((_) {
          print('[MyApp] 🔔 addPostFrameCallback FIRED');
          final nav = rootNavigatorKey.currentState;
          print('[MyApp] 🔔 nav=$nav');
          if (nav == null) {
            print('[MyApp] ❌ nav is null, returning');
            return;
          }

          final callState = callManager.currentState;
          final callPayload = callManager.activeCallPayload ?? <String, dynamic>{};
          print('[MyApp] 🔔 callState=$callState payload keys=${callPayload.keys.toList()}');

          // Helper to remove existing call route if any
          void _popIfCallShown() {
            print('[MyApp] 🔄 _popIfCallShown() called');
            try {
              if (nav.canPop()) {
                print('[MyApp] 🔄 Popping existing route');
                nav.pop();
              }
            } catch (e) {
              print('[MyApp] ❌ _popIfCallShown error: $e');
            }
          }

          // Show call screens as overlays on top of existing navigation
          if (callState == CallState.incomingRinging) {
            print('[MyApp] 📳 STATE: incomingRinging -> SHOWING IncomingCallScreen');
            _popIfCallShown();
            try {
              print('[MyApp] 📳 Pushing IncomingCallScreen');
              nav.push(MaterialPageRoute(
                builder: (_) => IncomingCallScreen(payload: callPayload),
                settings: const RouteSettings(name: 'incoming_call'),
                fullscreenDialog: true,
              ));
              print('[MyApp] ✅ IncomingCallScreen pushed successfully');
            } catch (e) {
              print('[MyApp] ❌ Error pushing IncomingCallScreen: $e');
            }
          } else if (callState == CallState.outgoingCalling) {
            print('[MyApp] 📞 STATE: outgoingCalling -> SHOWING CallingLoaderScreen');
            _popIfCallShown();
            try {
              print('[MyApp] 📞 Pushing CallingLoaderScreen');
              nav.push(MaterialPageRoute(
                builder: (_) => CallingLoaderScreen(payload: callPayload),
                settings: const RouteSettings(name: 'calling_loader'),
                fullscreenDialog: true,
              ));
              print('[MyApp] ✅ CallingLoaderScreen pushed successfully');
            } catch (e) {
              print('[MyApp] ❌ Error pushing CallingLoaderScreen: $e');
            }
          } else if (callState == CallState.inCall) {
            print('[MyApp] 📞 STATE: inCall -> SHOWING CallScreen');
            _popIfCallShown();
            try {
              print('[MyApp] 📞 Pushing CallScreen');
              final otherUserId = (callPayload['fromUserId'] ?? callPayload['toUserId']) as int? ?? 0;
              final isVideo = callPayload['isVideo'] as bool? ?? true;
              nav.push(MaterialPageRoute(
                builder: (_) => CallScreen(userId: otherUserId, video: isVideo),
                settings: const RouteSettings(name: 'in_call'),
                fullscreenDialog: true,
              ));
              print('[MyApp] ✅ CallScreen pushed successfully');
            } catch (e) {
              print('[MyApp] ❌ Error pushing CallScreen: $e');
            }
          } else if (callState == CallState.ended) {
            print('[MyApp] 📵 STATE: ended -> DISMISSING call screens');
            _popIfCallShown();
            try {
              callManager.reset();
            } catch (_) {}
          }
        });

        return MaterialApp(
          title: 'Social Chat App',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          navigatorKey: rootNavigatorKey,
          home: _buildAuthScreen(appNav),
          // Animate theme transitions for a smooth toggle
          builder: (context, child) {
            final themeData = themeMode == ThemeMode.dark ? AppTheme.darkTheme : AppTheme.lightTheme;
            return AnimatedTheme(
              data: themeData,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOut,
              child: child ?? const SizedBox(),
            );
          },
        );
      },
    );
  }

  /// Build the appropriate screen based on auth state (NO STACKING!)
  /// This replaces GoRouter with state-based navigation
  Widget _buildAuthScreen(AppNavigation appNav) {
    print('[MyApp] 🔐 _buildAuthScreen: authState=${appNav.authState}');
    
    switch (appNav.authState) {
      case AuthState.splash:
        print('[MyApp] 🔐 Building: SplashScreen');
        return const SplashScreen();
      
      case AuthState.getStarted:
        print('[MyApp] 🔐 Building: GetStartedScreen');
        return const GetStartedScreen();
      
      case AuthState.login:
        print('[MyApp] 🔐 Building: LoginScreen');
        return const LoginScreen();
      
      case AuthState.signup:
        print('[MyApp] 🔐 Building: SignupScreen');
        return const SignupScreen();
      
      case AuthState.authenticated:
        print('[MyApp] 🔐 Building: MainApp (authenticated) - MainApp watches AppStateManager internally');
        // MainApp watches appStateProvider internally, so we don't pass currentTab/showWelcome
        return const MainApp();
    }
  }
}
