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

  // Create global ChatStore instance
  final chatStore = ChatStore();

  // Inject ChatStore into WebSocket service so it can update state
  ChatWebSocketService().setChatStore(chatStore);

  // Attempt to initialize the global WebSocket connection if there is an existing session.
  try {
    final token = await ApiService.getToken();
    final userId = await ApiService.getUserId();
    if (token != null && userId != null && userId > 0) {
      // Ensure a single websocket connection is established before continuing
      try {
        print('[MAIN] connecting websocket for user=$userId');
        await ChatWebSocketService().connect(token, userId);
        print('[MAIN] websocket connected');
      } catch (e) {
        print('[WS INIT] connect failed: $e');
      }

      // Initialize call signaling after websocket connect so subscription can be created immediately
      try {
        // ignore: unused_local_variable
        final cs = CallSignalingService();
        print('[MAIN] CallSignalingService initialized');
      } catch (e) {
        print('[MAIN] CallSignalingService init error: $e');
      }

      // Initialize global call overlay manager so incoming calls are shown from any screen
      try {
        CallOverlayManager();
        print('[MAIN] CallOverlayManager initialized');
      } catch (e) {
        print('[MAIN] CallOverlayManager init error: $e');
      }
    }
  } catch (e) {
    print('[WS INIT] error checking session: $e');
  }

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
