import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as provider;
import 'src/app.dart';
import 'src/services/chat_websocket_service.dart';
import 'src/services/api_service.dart';
import 'src/services/call_signaling_service.dart';
import 'src/services/call_overlay_manager.dart';
import 'src/services/notification_service.dart';
import 'src/state/chat_store.dart';
import 'src/state/call_state_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print('\n\n===== [MAIN] ===== APP STARTING =====');

  // Create global ChatStore instance
  final chatStore = ChatStore();
  print('[MAIN] ✅ ChatStore created');

  // Inject ChatStore into WebSocket service so it can update state
  try {
    ChatWebSocketService().setChatStore(chatStore);
    print('[MAIN] ✅ ChatStore injected into WebSocketService');
  } catch (e) {
    print('[MAIN] ❌ Failed to inject ChatStore: $e');
  }

  // ALWAYS initialize CallSignalingService early so notification handler is registered
  // This ensures that when WebSocket connects (on login or app start), the handler is ready
  try {
    print('[MAIN] 🔄 Initializing CallSignalingService (ALWAYS, even if no session)...');
    // ignore: unused_local_variable
    final cs = CallSignalingService();
    print('[MAIN] ✅✅✅ CallSignalingService INITIALIZED - notification handler is READY ✅✅✅');
  } catch (e, st) {
    print('[MAIN] ❌❌❌ CRITICAL: CallSignalingService init FAILED: $e');
    print('[MAIN] ❌ Stack trace: $st');
  }

  // Reset any orphaned call state from previous incomplete calls (safety measure)
  try {
    final cm = CallStateManager();
    if (cm.currentState != CallState.idle) {
      print('[MAIN] ⚠️ WARNING: CallStateManager in state=${cm.currentState} on app startup');
      print('[MAIN] 🔄 Resetting orphaned call state to idle...');
      cm.reset();
      print('[MAIN] ✅ CallStateManager reset to idle');
    }
  } catch (e) {
    print('[MAIN] ⚠️ Could not reset CallStateManager: $e');
  }

  // Attempt to initialize the global WebSocket connection if there is an existing session.
  try {
    print('[MAIN] 🔄 Checking for existing session...');
    final token = await ApiService.getToken();
    final userId = await ApiService.getUserId();
    print('[MAIN] token=$token userId=$userId');
    
    if (token != null && userId != null && userId > 0) {
      // Ensure a single websocket connection is established before continuing
      try {
        print('[MAIN] 🔌 Connecting WebSocket for user=$userId...');
        await ChatWebSocketService().connect(token, userId);
        print('[MAIN] ✅ WebSocket CONNECTED');
        
        // Initialize notification service to listen to real-time notifications
        try {
          NotificationService().initialize();
          print('[MAIN] ✅ NotificationService initialized - real-time notifications active');
        } catch (e) {
          print('[MAIN] ⚠️ NotificationService init error: $e');
        }
      } catch (e) {
        print('[MAIN] ⚠️ WebSocket connection failed: $e');
      }

      // Initialize global call overlay manager so incoming calls are shown from any screen
      try {
        CallOverlayManager();
        print('[MAIN] ✅ CallOverlayManager initialized');
      } catch (e) {
        print('[MAIN] ⚠️ CallOverlayManager init error: $e');
      }
    } else {
      print('[MAIN] ⚠️ No existing session (token or userId missing)');
    }
  } catch (e, st) {
    print('[MAIN] ❌ Error checking session: $e');
    print('[MAIN] Stack trace: $st');
  }

  print('[MAIN] ===== APP INITIALIZATION COMPLETE =====\n');

  runApp(
    provider.MultiProvider(
      providers: [
        provider.ChangeNotifierProvider.value(value: chatStore),
        provider.ChangeNotifierProvider.value(value: CallStateManager()),
        provider.ChangeNotifierProvider.value(value: NotificationService()),
      ],
      child: const ProviderScope(child: MyApp()),
    ),
  );
}
