import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/app_state_manager.dart';
import '../screens/home/home_screen.dart';
import '../screens/chats/chats_screen.dart';
import '../screens/calls/calls_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/welcome/welcome_screen.dart';

/// Main app with bottom tab navigation
/// Uses IndexedStack to maintain state on all tabs (WhatsApp-style)
/// Watches AppStateManager for tab changes
class MainApp extends ConsumerWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);
    final stateManager = ref.read(appStateProvider.notifier);

    // Use appState's current tab, not constructor parameter
    final currentTabFromState = appState.currentTab;
    final showWelcomeFromState = appState.showWelcome;

    print('[MainApp] 🏗️ BUILD CALLED - currentTab=$currentTabFromState (index=${currentTabFromState.index})');

    // Stack for welcome screen overlay
    final screens = [
      const HomeScreen(),
      const ChatsScreen(),
      CallsScreen(),
      const ProfileScreen(),
    ];

    final tabIndex = currentTabFromState.index;
    
    print('[MainApp] 🏗️ Building IndexedStack with index=$tabIndex (showing ${['HomeScreen', 'ChatsScreen', 'CallsScreen', 'ProfileScreen'][tabIndex]})');

    return WillPopScope(
      onWillPop: () async {
        // If on home tab, allow system to close app
        if (currentTabFromState == MainTab.home) {
          return true; // Allow back button to close app
        }
        // Otherwise, go to home tab
        stateManager.goToHomeTab();
        return false; // Prevent default back behavior
      },
      child: Stack(
        children: [
          Scaffold(
            body: IndexedStack(
              index: tabIndex,
              children: screens,
            ),
            bottomNavigationBar: BottomNavigationBar(
              currentIndex: tabIndex,
              type: BottomNavigationBarType.fixed,
              onTap: (index) {
                final tab = MainTab.values[index];
                stateManager.switchTab(tab);
              },
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.home),
                  label: 'Home',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.chat),
                  label: 'Chats',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.call),
                  label: 'Calls',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
          ),
          // Welcome screen overlay (if first login)
          if (showWelcomeFromState)
            GestureDetector(
              onTap: () => stateManager.dismissWelcome(),
              child: Container(
                color: Colors.black87,
                child: Center(
                  child: GestureDetector(
                    onTap: () {}, // Prevent dismiss on content tap
                    child: const WelcomeScreen(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
