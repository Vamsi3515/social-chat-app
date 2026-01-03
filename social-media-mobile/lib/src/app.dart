import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as provider;
import 'navigation/root_navigator_key.dart';
import 'state/call_state_manager.dart';
import 'state/app_state_manager.dart';
import 'services/api_service.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/get_started/get_started_screen.dart';
import 'screens/login/login_screen.dart';
import 'screens/signup/signup_screen.dart';
import 'screens/main_app.dart';
import 'screens/calls/incoming_call_screen.dart';
import 'screens/calls/calling_loader_screen.dart';
import 'screens/call_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/search/search_screen.dart';
import 'screens/notifications/notifications_screen.dart';
import 'screens/followers_list_screen.dart';
import 'screens/create_post/create_post_screen.dart';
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
        print('[MyApp] 🏗️ BUILD CALLED - callState=${callManager.currentState}');
        
        // Schedule navigation changes after build frame to avoid modifying navigator during build
        WidgetsBinding.instance.addPostFrameCallback((_) {
          print('[MyApp] ===== 🔔 addPostFrameCallback FIRED =====');
          print('[MyApp] 🔔 CallStateManager callState=${callManager.currentState}');
          print('[MyApp] 🔔 CallStateManager activeCallPayload=${callManager.activeCallPayload}');
          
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

          // Helper to check if a route with given name is already in stack
          bool _isRouteShown(String routeName) {
            bool found = false;
            nav.popUntil((route) {
              if (route.settings.name == routeName) {
                found = true;
                return true;
              }
              return false;
            });
            // Important: push back the route we just popped if we didn't find it
            if (!found) {
              // The popUntil removed all routes looking for routeName
              // We need to restore the app state
              return false;
            }
            return found;
          }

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
              final channelName = callPayload['channelName'] as String? ?? 'unknown';
              final otherUserId = (callPayload['fromUserId'] ?? callPayload['toUserId']) as int? ?? 0;
              final isVideo = callPayload['isVideo'] as bool? ?? true;
              print('[MyApp] 📞 channelName=$channelName, otherUserId=$otherUserId, isVideo=$isVideo');
              nav.push(MaterialPageRoute(
                builder: (_) => CallScreen(channelName: channelName, otherUserId: otherUserId, isVideo: isVideo),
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
        });

        return MaterialApp(
          title: 'Social Chat App',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          navigatorKey: rootNavigatorKey,
          home: Stack(
            children: [
              _buildAuthScreen(appNav),
              // Modal screens stack on top
              if (appNav.openModal != ModalScreen.none)
                _buildModalScreen(appNav.openModal, ref),
            ],
          ),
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

  /// Build modal screens that appear on top of authenticated content
  Widget _buildModalScreen(ModalScreen modal, WidgetRef ref) {
    print('[MyApp] 📱 Opening modal: $modal');
    
    return GestureDetector(
      onTap: () => ref.read(appStateProvider.notifier).closeModal(),
      child: Material(
        color: Colors.black.withAlpha(102), // Semi-transparent dark overlay
        child: GestureDetector(
          onTap: () {}, // Prevent closing when tapping the screen content
          child: _buildModalContent(modal),
        ),
      ),
    );
  }

  /// Build the content of the modal
  Widget _buildModalContent(ModalScreen modal) {
    switch (modal) {
      case ModalScreen.none:
        return const SizedBox.shrink();
      case ModalScreen.settings:
        return const SettingsScreen();
      case ModalScreen.search:
        return const SearchScreen();
      case ModalScreen.notifications:
        return const NotificationsScreen();
      case ModalScreen.followers:
        // Get current user ID for followers list
        return FutureBuilder<int?>(
          future: ApiService.getUserId(),
          builder: (context, snapshot) {
            if (snapshot.hasData && snapshot.data != null) {
              return FollowersListScreen(
                userId: snapshot.data!,
                title: 'Followers',
                isFollowing: false,
              );
            }
            return const Center(child: CircularProgressIndicator());
          },
        );
      case ModalScreen.createPost:
        return const CreatePostScreen();
    }
  }
}
