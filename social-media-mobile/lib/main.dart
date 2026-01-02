import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as provider;
import 'src/app.dart';
import 'src/services/chat_websocket_service.dart';
import 'src/services/api_service.dart';
import 'src/services/call_signaling_service.dart';
import 'src/services/call_overlay_manager.dart';
import 'src/state/chat_store.dart';
import 'src/state/call_state_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print('[MAIN] ===== APP STARTING =====');

  // Create global ChatStore instance
  final chatStore = ChatStore();

  // Inject ChatStore into WebSocket service so it can update state
  ChatWebSocketService().setChatStore(chatStore);
  print('[MAIN] ✅ ChatStore injected into WebSocketService');

  // ALWAYS initialize CallSignalingService early so notification handler is registered
  // This ensures that when WebSocket connects (on login or app start), the handler is ready
  try {
    print('[MAIN] 🔄 Initializing CallSignalingService (ALWAYS, even if no session)');
    // ignore: unused_local_variable
    final cs = CallSignalingService();
    print('[MAIN] ✅ CallSignalingService initialized - notification handler is ready');
  } catch (e) {
    print('[MAIN] ❌ CallSignalingService init error: $e');
  }

  // Attempt to initialize the global WebSocket connection if there is an existing session.
  try {
    final token = await ApiService.getToken();
    final userId = await ApiService.getUserId();
    if (token != null && userId != null && userId > 0) {
      // Ensure a single websocket connection is established before continuing
      try {
        print('[MAIN] 🔌 connecting websocket for user=$userId');
        await ChatWebSocketService().connect(token, userId);
        print('[MAIN] ✅ websocket connected');
      } catch (e) {
        print('[WS INIT] ❌ connect failed: $e');
      }

      // Initialize global call overlay manager so incoming calls are shown from any screen
      try {
        CallOverlayManager();
        print('[MAIN] ✅ CallOverlayManager initialized');
      } catch (e) {
        print('[MAIN] ❌ CallOverlayManager init error: $e');
      }
    } else {
      print('[MAIN] ⚠️ No existing session (token or userId missing)');
    }
  } catch (e) {
    print('[WS INIT] ❌ error checking session: $e');
  }

  print('[MAIN] ===== APP INITIALIZATION COMPLETE =====');

  runApp(
    provider.MultiProvider(
      providers: [
        provider.ChangeNotifierProvider.value(value: chatStore),
        provider.ChangeNotifierProvider.value(value: CallStateManager()),
      ],
      child: const ProviderScope(child: MyApp()),
    ),
  );
}
