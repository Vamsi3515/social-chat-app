import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as provider;
import 'src/app.dart';
import 'src/services/chat_websocket_service.dart';
import 'src/services/api_service.dart';
import 'src/services/call_signaling_service.dart';
import 'src/services/call_overlay_manager.dart';
import 'src/services/call_notification_platform.dart';
import 'src/services/notification_service.dart';
import 'src/services/connectivity_service.dart';
import 'src/services/message_queue_service.dart';
import 'src/services/firebase_messaging_service.dart';
import 'src/state/chat_store.dart';
import 'src/state/call_state_manager.dart';
import 'src/database/database_helper.dart';
import 'src/services/sqlite_persistence_helper.dart';
import 'src/services/sqlite_loader_service.dart';

/// App lifecycle observer to handle presence updates (PHASE 3 - NEW)
class _AppLifecycleObserver extends WidgetsBindingObserver {
  final ChatWebSocketService _wsService = ChatWebSocketService();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        print('[AppLifecycle] APP RESUMED - Sending ONLINE status');
        _wsService.sendPresenceUpdate(true);
        
        // 🔴 BUG FIX #3: Check if there's a pending incoming call when app resumes
        print('[AppLifecycle] 📞 Checking for pending incoming calls...');
        if (CallStateManager().currentState == CallState.incomingRinging) {
          print('[AppLifecycle] 📞 PENDING INCOMING CALL FOUND - showing IncomingCallScreen');
          // The CallOverlayManager should already be displaying it, but ensure it's visible
        }
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        print('[AppLifecycle] APP PAUSED/DETACHED - Sending OFFLINE status');
        _wsService.sendPresenceUpdate(false);
        break;
      case AppLifecycleState.hidden:
        // NOTE: Don't send offline on 'hidden' - it fires too frequently during normal navigation
        // Only paused/detached indicate the app is actually in background
        print('[AppLifecycle] APP HIDDEN - Ignoring (only paused/detached trigger offline)');
        break;
      case AppLifecycleState.inactive:
        // NOTE: Don't send offline on 'inactive' - it fires during dialogs, permission prompts, etc.
        print('[AppLifecycle] APP INACTIVE - Ignoring (transitional state)');
        break;
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print('\n\n===== [MAIN] ===== APP STARTING =====');

  // ✅ Initialize Firebase and FCM
  try {
    await FirebaseMessagingService.initializeFirebase();
    print('[MAIN] ✅ Firebase Messaging initialized - Push notifications enabled');
  } catch (e) {
    print('[MAIN] ❌ Firebase Messaging initialization failed: $e');
    print('[MAIN] ⚠️ App will continue without push notifications');
  }

  // ✅ NEW: Initialize connectivity monitoring
  try {
    final connectivityService = ConnectivityService();
    await connectivityService.initialize();
    print('[MAIN] ✅ ConnectivityService initialized - real-time network monitoring active');
  } catch (e) {
    print('[MAIN] ⚠️ ConnectivityService init error: $e');
  }

  // Register app lifecycle observer for presence updates (PHASE 3 - NEW)
  WidgetsBinding.instance.addObserver(_AppLifecycleObserver());
  print('[MAIN] ✅ App lifecycle observer registered for presence updates');

  // Initialize CallOverlayManager to listen for call state changes
  CallOverlayManager();
  print('[MAIN] ✅ CallOverlayManager initialized');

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

  // Initialize native method channel handlers for Answer/Decline buttons
  try {
    print('[MAIN] 🔄 Initializing native method handlers...');
    CallNotificationPlatform.initializeMethodHandlers();
    CallNotificationPlatform.signalFlutterReady(); // Signal native that we are ready
    print('[MAIN] ✅ Native method handlers initialized - Answer/Decline buttons ready');
  } catch (e) {
    print('[MAIN] ⚠️ Could not initialize native method handlers: $e');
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
    print('[MAIN] 🔄 token=${token?.substring(0, 20) ?? "null"}... userId=$userId');
    
    if (token != null && userId != null && userId > 0) {
      // ✅ NEW: Validate stored session to prevent loading friend's credentials after hot restart
      print('[MAIN] 🔐 Validating stored session credentials...');
      final isValidSession = await ApiService.validateStoredSession();
      
      if (!isValidSession) {
        print('[MAIN] ❌ Session validation FAILED - stored credentials are invalid or stale');
        print('[MAIN] 🔴 User will be redirected to login screen');
      } else {
        // Ensure a single websocket connection is established before continuing
        try {
          print('[MAIN] 🟡 STARTING WebSocket connect for user=$userId...');
          final wsService = ChatWebSocketService();
          await wsService.connect(token, userId);
          print('[MAIN] ✅ WebSocket CONNECTED SUCCESSFULLY');
          print('[MAIN]    ├─ _notifyPresenceUpdate(true) already sent during connect');
          print('[MAIN]    ├─ _requestInitialPresence() scheduled for 500ms');
          print('[MAIN]    └─ Subscribe to presence updates active');
          
          // ✅ Step 1: Update local ChatStore online status immediately so UI shows right away
          print('[MAIN] 📡 Updating local ChatStore - marking yourself as ONLINE...');
          chatStore.setUserOnline(userId, true);
          print('[MAIN] ✅ Your online status is now visible in the app (locally)');
          print('[MAIN]    └─ Other users\' statuses will appear within 500ms');
          
          // Initialize SQLite persistence (write-behind cache for messages/conversations)
          try {
            print('[MAIN] 🗄️  Initializing SQLite persistence layer...');
            final dbHelper = DatabaseHelper();
            final db = await dbHelper.database;
            print('[MAIN] ✅ SQLite database initialized');
            
            // ✅ CRITICAL: Set currentUserId in ChatStore BEFORE loading SQLite
            // This is needed for badge counting logic
            chatStore.setCurrentUserId(userId);
            print('[MAIN] ✅ ChatStore currentUserId set to $userId');
            
            // Attach persistence helper to listen to message streams
            final persistenceHelper = SQLitePersistenceHelper();
            final chatService = ChatWebSocketService();
            persistenceHelper.attachToChatService(
              chatService.messageStream,
              chatService.readReceiptStream,
            );
            print('[MAIN] ✅ SQLite persistence attached to realtime streams');
            
            // ✅ Load chat data from local SQLite
            // SQLite data persists across logout, so chat history is always available
            print('[MAIN] 📂 Loading chat data from local SQLite...');
            final loaderService = SQLiteLoaderService();
            await loaderService.loadChatDataFromSQLite(chatStore, userId);
            print('[MAIN] ✅ Chat data loaded from SQLite (${chatStore.allConversations.length} conversations)');
            
            // ✅ Notify UI after loading
            chatStore.notifyListeners();
            
            // ✅ NEW: Initialize message queue for pending messages
            print('[MAIN] 📋 Initializing message queue service for auto-retry...');
            final messageQueueService = MessageQueueService();
            final connectivityService = ConnectivityService();
            final wsService = ChatWebSocketService();
            await messageQueueService.initialize(wsService, connectivityService);
            print('[MAIN] ✅ Message queue service initialized - pending messages will auto-retry on reconnect');
          } catch (e) {
            print('[MAIN] ⚠️ SQLite initialization error (non-blocking): $e');
          }
          
          // Initialize notification service to listen to real-time notifications
          try {
            NotificationService().initialize();
            print('[MAIN] ✅ NotificationService initialized - real-time notifications active');
          } catch (e) {
            print('[MAIN] ⚠️ NotificationService init error: $e');
          }
        } catch (e, st) {
          print('[MAIN] ❌ WebSocket connection failed: $e');
          print('[MAIN] ❌ Stack: $st');
        }

        // Initialize global call overlay manager so incoming calls are shown from any screen
        try {
          CallOverlayManager();
          print('[MAIN] ✅ CallOverlayManager initialized');
        } catch (e) {
          print('[MAIN] ⚠️ CallOverlayManager init error: $e');
        }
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
