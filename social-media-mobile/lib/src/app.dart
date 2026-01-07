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
        
        // NOTE: Removed addPostFrameCallback that was causing Navigator._history.isNotEmpty crash
        // The CallStateManager push/pop operations were interfering with Flutter's Navigator rebuild cycle
        // SOLUTION: Call screens should be handled via AppStateManager state-based modals (not Navigator.push)
        
        return MaterialApp(
          title: 'Social Chat App',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: Scaffold(
            // Scaffold provides Overlay for Material widgets like BottomNavigationBar
            body: Stack(
              children: [
                _buildAuthScreen(appNav),
                // Modal screens stack on top (settings, search, notifications, etc)
                if (appNav.openModal != ModalScreen.none)
                  _buildModalScreen(appNav.openModal, ref),
                // Call screens stack on top of everything (incoming call, dialing, in-call)
                if (callManager.currentState != CallState.idle)
                  IgnorePointer(
                    ignoring: false,
                    child: _buildCallScreen(callManager.currentState, callManager.activeCallPayload ?? {}),
                  ),
              ],
            ),
          ),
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

  /// Build call screen overlays (incoming call, dialing, in-call)
  /// These appear on top of all other screens as full-screen overlays
  Widget _buildCallScreen(CallState callState, Map<String, dynamic> payload) {
    print('[MyApp] 📱 Building call screen: $callState');

    switch (callState) {
      case CallState.incomingRinging:
        return IncomingCallScreen(payload: payload);

      case CallState.outgoingCalling:
        return CallingLoaderScreen(payload: payload);

      case CallState.inCall:
        final channelName = payload['channelName'] as String? ?? 'unknown';
        final otherUserId = (payload['fromUserId'] ?? payload['toUserId']) as int? ?? 0;
        final isVideo = payload['isVideo'] as bool? ?? true;
        return CallScreen(
          channelName: channelName,
          otherUserId: otherUserId,
          isVideo: isVideo,
        );

      case CallState.idle:
      case CallState.ended:
        return const SizedBox.shrink();
    }
  }
}
