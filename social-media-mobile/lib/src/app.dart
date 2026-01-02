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
  
  // Track previous call state to detect changes
  static CallState _previousCallState = CallState.idle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final appNav = ref.watch(appStateProvider);
    
    return provider.Consumer<CallStateManager>(
      builder: (context, callManager, _) {
        print('[MyApp] 🏗️ BUILD CALLED - callState=${callManager.currentState}');
        
        final currentCallState = callManager.currentState;
        final callStateChanged = currentCallState != _previousCallState;
        
        if (callStateChanged) {
          print('[MyApp] 🔔 CALL STATE CHANGED: ${_previousCallState} -> ${currentCallState}');
          _previousCallState = currentCallState;
        } else {
          print('[MyApp] ⚠️ Build called but NO state change (previous=${_previousCallState})');
        }
        
        // Schedule navigation changes after build frame to avoid modifying navigator during build
        // ONLY process if call state actually changed
        if (callStateChanged) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            print('[MyApp] ===== 🔔 addPostFrameCallback FIRED (state change) =====');
            print('[MyApp] 🔔 Current state: ${currentCallState}');
            print('[MyApp] 🔔 Previous state: ${_previousCallState}');
            
            final nav = rootNavigatorKey.currentState;
            print('[MyApp] 🔔 rootNavigatorKey.currentState=$nav');
            if (nav == null) {
              print('[MyApp] ❌ ERROR: rootNavigatorKey.currentState is NULL!');
              print('[MyApp] ❌ Cannot navigate without navigator state!');
              return;
            }

            final callState = callManager.currentState;
            final callPayload = callManager.activeCallPayload ?? <String, dynamic>{};
            print('[MyApp] ✅ nav is valid, callState=$callState');
            print('[MyApp] ✅ payload keys=${callPayload.keys.toList()}');

            // Helper to remove existing call route if any
            void _popIfCallShown() {
              print('[MyApp] 🔄 _popIfCallShown() CHECKING if route exists to pop');
              try {
                if (nav.canPop()) {
                  print('[MyApp] 🔄 ✅ Can pop, POPPING existing call route');
                  nav.pop();
                } else {
                  print('[MyApp] 🔄 ⚠️ Cannot pop (only root route exists)');
                }
              } catch (e) {
                print('[MyApp] 🔄 ❌ Error in _popIfCallShown: $e');
              }
            }

            // Show call screens as overlays on top of existing navigation
            if (callState == CallState.incomingRinging) {
            print('[MyApp] ===== 📳 STATE: incomingRinging -> SHOWING IncomingCallScreen =====');
            _popIfCallShown();
            try {
              print('[MyApp] 📳 About to push IncomingCallScreen');
              nav.push(MaterialPageRoute(
                builder: (_) => IncomingCallScreen(payload: callPayload),
                settings: const RouteSettings(name: 'incoming_call'),
                fullscreenDialog: true,
              ));
              print('[MyApp] ✅ IncomingCallScreen PUSHED successfully');
            } catch (e) {
              print('[MyApp] ❌ ERROR pushing IncomingCallScreen: $e');
              print('[MyApp] ❌ Stack trace: ${StackTrace.current}');
            }
          } else if (callState == CallState.outgoingCalling) {
            print('[MyApp] ===== 📞 STATE: outgoingCalling -> SHOWING CallingLoaderScreen =====');
            _popIfCallShown();
            try {
              print('[MyApp] 📞 About to push CallingLoaderScreen');
              nav.push(MaterialPageRoute(
                builder: (_) => CallingLoaderScreen(payload: callPayload),
                settings: const RouteSettings(name: 'calling_loader'),
                fullscreenDialog: true,
              ));
              print('[MyApp] ✅ CallingLoaderScreen PUSHED successfully');
            } catch (e) {
              print('[MyApp] ❌ ERROR pushing CallingLoaderScreen: $e');
              print('[MyApp] ❌ Stack trace: ${StackTrace.current}');
            }
          } else if (callState == CallState.inCall) {
            print('[MyApp] ===== 📞 STATE: inCall -> SHOWING CallScreen =====');
            _popIfCallShown();
            try {
              print('[MyApp] 📞 About to push CallScreen');
              final otherUserId = (callPayload['fromUserId'] ?? callPayload['toUserId']) as int? ?? 0;
              final isVideo = callPayload['isVideo'] as bool? ?? true;
              print('[MyApp] 📞 otherUserId=$otherUserId, isVideo=$isVideo');
              nav.push(MaterialPageRoute(
                builder: (_) => CallScreen(userId: otherUserId, video: isVideo),
                settings: const RouteSettings(name: 'in_call'),
                fullscreenDialog: true,
              ));
              print('[MyApp] ✅ CallScreen PUSHED successfully');
            } catch (e) {
              print('[MyApp] ❌ ERROR pushing CallScreen: $e');
              print('[MyApp] ❌ Stack trace: ${StackTrace.current}');
            }
          } else if (callState == CallState.ended) {
            print('[MyApp] ===== 📵 STATE: ended -> DISMISSING call screens =====');
            _popIfCallShown();
            try {
              print('[MyApp] 📵 Calling callManager.reset()');
              callManager.reset();
              print('[MyApp] ✅ callManager.reset() completed');
            } catch (e) {
              print('[MyApp] ❌ Error in reset: $e');
            }
          } else {
            print('[MyApp] ⚠️ callState=$callState (no action needed)');
          }
          });  // Close addPostFrameCallback
        } else {
          print('[MyApp] ⚠️ Build called but state did not change, skipping navigation callback');
        }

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
