import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../firebase_options.dart';
import 'api_service.dart';

/// Firebase Cloud Messaging Service
/// Handles push notifications for both Android and iOS
class FirebaseMessagingService {
  static final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;

  /// Initialize Firebase and FCM
  static Future<void> initializeFirebase() async {
    print('[FCM] 🚀🚀🚀 initializeFirebase() CALLED 🚀🚀🚀');
    
    if (_isInitialized) {
      print('[FCM] ℹ️ Firebase already initialized, skipping...');
      return;
    }

    try {
      print('[FCM] 🔄 Initializing Firebase...');
      print('[FCM] DEBUG: About to call Firebase.initializeApp()');

      // Initialize Firebase with platform-specific options
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      print('[FCM] ✅ Firebase initialized');
      print('[FCM] DEBUG: Firebase.initializeApp() completed successfully');

      // Request notification permissions
      await _requestNotificationPermissions();

      // Initialize local notifications (for displaying UI)
      await _initializeLocalNotifications();

      // Setup message handlers
      _setupMessageHandlers();

      // Get FCM token and send to backend
      await _getFCMTokenAndSync();

      _isInitialized = true;
      print('[FCM] ✅ Firebase Messaging Service initialized successfully');
    } catch (e) {
      print('[FCM] ❌ Error initializing Firebase: $e');
      rethrow;
    }
  }

  /// Request notification permissions (iOS 10+, Android 13+)
  static Future<void> _requestNotificationPermissions() async {
    try {
      print('[FCM] 🔐 Requesting notification permissions...');

      final settings = await _firebaseMessaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      print('[FCM] 📍 Permission status: ${settings.authorizationStatus}');

      // Check if authorized
      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        print('[FCM] ✅ Notifications authorized');
      } else if (settings.authorizationStatus ==
          AuthorizationStatus.provisional) {
        print('[FCM] ⚠️ Provisional notification permission granted');
      } else {
        print('[FCM] ❌ Notification permission denied');
      }
    } catch (e) {
      print('[FCM] ❌ Error requesting permissions: $e');
    }
  }

  /// Initialize local notifications for displaying notification UI
  static Future<void> _initializeLocalNotifications() async {
    try {
      print('[FCM] 🔄 Initializing local notifications...');

      // Android setup
      const AndroidInitializationSettings androidInitSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      // iOS setup
      const DarwinInitializationSettings iosInitSettings =
          DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const InitializationSettings initSettings = InitializationSettings(
        android: androidInitSettings,
        iOS: iosInitSettings,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _handleNotificationTap,
        onDidReceiveBackgroundNotificationResponse: _handleNotificationTap,
      );

      print('[FCM] ✅ Local notifications initialized');

      // Create notification channels for Android
      await _createNotificationChannels();
    } catch (e) {
      print('[FCM] ❌ Error initializing local notifications: $e');
    }
  }

  /// Create Android notification channels
  static Future<void> _createNotificationChannels() async {
    try {
      const AndroidNotificationChannel defaultChannel =
          AndroidNotificationChannel(
        'default_channel',
        'Default Notifications',
        description: 'Default notification channel',
        importance: Importance.high,
        sound: RawResourceAndroidNotificationSound('notification'),
      );

      const AndroidNotificationChannel chatChannel =
          AndroidNotificationChannel(
        'chat_channel',
        'Chat Messages',
        description: 'Notifications for new chat messages',
        importance: Importance.high,
        sound: RawResourceAndroidNotificationSound('notification'),
      );

      const AndroidNotificationChannel interactionChannel =
          AndroidNotificationChannel(
        'interaction_channel',
        'Interactions',
        description:
            'Notifications for likes, comments, mentions, and follows',
        importance: Importance.high,
        sound: RawResourceAndroidNotificationSound('notification'),
      );

      const AndroidNotificationChannel callChannel =
          AndroidNotificationChannel(
        'call_channel',
        'Calls',
        description: 'Notifications for incoming calls',
        importance: Importance.max,
        sound: RawResourceAndroidNotificationSound('notification'),
        enableVibration: true,
        enableLights: true,
      );

      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(defaultChannel);

      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(chatChannel);

      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(interactionChannel);

      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(callChannel);

      print('[FCM] ✅ Android notification channels created');
    } catch (e) {
      print('[FCM] ⚠️ Error creating notification channels: $e');
    }
  }

  /// Setup message handlers for different states
  static void _setupMessageHandlers() {
    print('[FCM] 🔧 Setting up message handlers...');

    // Handle foreground messages (app is open)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('[FCM] 📬 Foreground message received: ${message.messageId}');
      print('[FCM] Title: ${message.notification?.title}');
      print('[FCM] Body: ${message.notification?.body}');
      print('[FCM] Data: ${message.data}');

      _showLocalNotification(
        message.notification?.title ?? 'Notification',
        message.notification?.body ?? '',
        message.data,
        message.notification?.android?.smallIcon,
      );
    });

    // Handle background message tap (app is in background/terminated)
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      print('[FCM] 📲 App opened from notification: ${message.messageId}');
      print('[FCM] Data: ${message.data}');
      _handleMessageOpenedApp(message);
    });

    // Handle background messages (app is terminated)
    FirebaseMessaging.onBackgroundMessage(_handleBackgroundMessage);

    print('[FCM] ✅ Message handlers registered');
  }

  /// Handle notification tap
  static void _handleNotificationTap(NotificationResponse response) {
    print('[FCM] 👆 Notification tapped: ${response.payload}');
    // Navigation logic can be added here
    // Example: if (response.payload.contains('chat')) navigateToChatScreen();
  }

  /// Handle message when app is opened from notification
  static void _handleMessageOpenedApp(RemoteMessage message) {
    print('[FCM] 🔗 Handling message opened app: ${message.data}');
    // Add navigation logic here based on notification type
    // For example:
    // final type = message.data['type'];
    // if (type == 'chat') navigateToChatScreen(message.data['userId']);
    // else if (type == 'like') navigateToPostScreen(message.data['postId']);
  }

  /// Handle background message (static top-level function)
  @pragma('vm:entry-point')
  static Future<void> _handleBackgroundMessage(RemoteMessage message) async {
    print('[FCM] 🔔 Background message received: ${message.messageId}');
    print('[FCM] Title: ${message.notification?.title}');
    print('[FCM] Body: ${message.notification?.body}');
    print('[FCM] Data: ${message.data}');

    // Show local notification even in background
    await _showLocalNotification(
      message.notification?.title ?? 'Notification',
      message.notification?.body ?? '',
      message.data,
      message.notification?.android?.smallIcon,
    );
  }

  /// Show local notification
  static Future<void> _showLocalNotification(
    String title,
    String body,
    Map<String, dynamic> data,
    String? smallIcon,
  ) async {
    try {
      final channelId = data['channel'] ?? 'default_channel';

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        'default_channel',
        'Default Notifications',
        channelDescription: 'Default notification channel',
        importance: Importance.high,
        priority: Priority.high,
        sound: RawResourceAndroidNotificationSound('notification'),
        enableVibration: true,
        playSound: true,
      );

      const DarwinNotificationDetails iosDetails =
          DarwinNotificationDetails(
        sound: 'default.caf',
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const NotificationDetails notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _localNotifications.show(
        DateTime.now().millisecond,
        title,
        body,
        notificationDetails,
        payload: data.toString(),
      );

      print('[FCM] ✅ Local notification shown');
    } catch (e) {
      print('[FCM] ❌ Error showing notification: $e');
    }
  }

  /// Get FCM token and send to backend
  static Future<void> _getFCMTokenAndSync() async {
    try {
      print('[FCM] 🔑 Getting FCM token...');
      print('[FCM] DEBUG: _firebaseMessaging instance: ${_firebaseMessaging.hashCode}');

      final token = await _firebaseMessaging.getToken();
      print('[FCM] 🔑 FCM Token generated: $token');
      print('[FCM] DEBUG: Token is null? ${token == null}');
      print('[FCM] DEBUG: Token is empty? ${token?.isEmpty ?? 'N/A'}');
      print('[FCM] DEBUG: Token length: ${token?.length ?? 0}');

      if (token != null && token.isNotEmpty) {
        print('[FCM] ✅ Valid token received, attempting to save to backend...');
        // Send token to backend
        try {
          print('[FCM] DEBUG: Calling ApiService.saveFCMToken()...');
          await ApiService.saveFCMToken(token);
          print('[FCM] ✅ FCM token saved to backend');
        } catch (e) {
          print('[FCM] ⚠️ Failed to save token to backend: $e');
          print('[FCM] DEBUG: Exception type: ${e.runtimeType}');
          print('[FCM] DEBUG: Full stack: ${StackTrace.current}');
        }
      } else {
        print('[FCM] ❌ Token is null or empty! Cannot save.');
      }

      // Listen for token refresh
      print('[FCM] DEBUG: Setting up token refresh listener...');
      _firebaseMessaging.onTokenRefresh.listen((newToken) {
        print('[FCM] 🔄 FCM Token refreshed: $newToken');
        print('[FCM] DEBUG: Refresh token length: ${newToken.length}');
        // Update token on backend
        ApiService.saveFCMToken(newToken).catchError((e) {
          print('[FCM] ⚠️ Failed to update token on refresh: $e');
          print('[FCM] DEBUG: Refresh exception type: ${e.runtimeType}');
        });
      });

      print('[FCM] ✅ FCM token sync completed');
    } catch (e) {
      print('[FCM] ❌ Error getting FCM token: $e');
      print('[FCM] DEBUG: Fatal exception type: ${e.runtimeType}');
      print('[FCM] DEBUG: Stack trace: ${StackTrace.current}');
    }
  }

  /// Send a test notification (for testing purposes)
  static Future<void> sendTestNotification({
    required String title,
    required String body,
    Map<String, String>? data,
  }) async {
    await _showLocalNotification(
      title,
      body,
      data ?? {},
      null,
    );
  }
}
