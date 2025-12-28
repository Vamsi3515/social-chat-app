import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'src/app.dart';
import 'src/services/chat_websocket_service.dart';
import 'src/services/api_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Attempt to initialize the global WebSocket connection if there is an existing session.
  try {
    final token = await ApiService.getToken();
    final userId = await ApiService.getUserId();
    if (token != null && userId != null && userId > 0) {
      // Fire-and-forget connecting at app start; screens will await readyFuture where needed.
      ChatWebSocketService().connect(token, userId).catchError((e) {
        print('[WS INIT] connect failed: $e');
      });
    }
  } catch (e) {
    print('[WS INIT] error checking session: $e');
  }

  runApp(const ProviderScope(child: MyApp()));
}
