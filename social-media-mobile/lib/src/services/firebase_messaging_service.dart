import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'dart:typed_data';
import '../../firebase_options.dart';
import 'api_service.dart';

/// Handle background messages - MUST be top-level function with @pragma
/// This is called by native Firebase code
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  print('[FCM] 🔔🔔🔔 BACKGROUND MESSAGE HANDLER CALLED 🔔🔔🔔');
  print('[FCM] messageId: ${message.messageId}');
  print('[FCM] notification: ${message.notification}');
  print('[FCM] data: ${message.data}');
  
  // Initialize Firebase if needed
  try {
    await Firebase.initializeApp();
  } catch (e) {
    print('[FCM] Firebase already initialized or error: $e');
  }
  
  // Show notification for background messages
  try {
    await FirebaseMessagingService._handleBackgroundMessage(message);
    print('[FCM] ✅ Background message handled successfully');
  } catch (e) {
    print('[FCM] ❌ Error handling background message: $e');
  }
}

/// Firebase Cloud Messaging Service
/// Handles push notifications for both Android and iOS
class FirebaseMessagingService {
  static final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;
  
  // Track active call notifications by caller ID
  static Map<int, Map<String, dynamic>> _activeCallNotifications = {}; // callerId -> {notificationId, callerName}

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
      
      // Set background message handler - MUST be called before any background messages
      print('[FCM] 🔧 Setting background message handler...');
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      print('[FCM] ✅ Background message handler registered');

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
      print('[FCM] 📬 FOREGROUND MESSAGE RECEIVED: ${message.messageId}');
      print('[FCM] Title: ${message.notification?.title}');
      print('[FCM] Body: ${message.notification?.body}');
      print('[FCM] Data: ${message.data}');
      print('[FCM] DEBUG: Notification object: ${message.notification}');
      print('[FCM] DEBUG: Has title? ${message.notification?.title != null}');
      print('[FCM] DEBUG: Has body? ${message.notification?.body != null}');

      // Show our local notification (don't rely on system notification)
      _showLocalNotification(
        message.notification?.title ?? 'Notification',
        message.notification?.body ?? '',
        message.data,
        message.notification?.android?.smallIcon,
      );
      print('[FCM] ✅ Foreground message processed and local notification shown');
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
    print('[FCM] 👆 Notification tapped');
    print('[FCM] 👆 Payload: ${response.payload}');
    print('[FCM] 👆 ID: ${response.id}');
    print('[FCM] 👆 Action ID: ${response.actionId}');
    // Notification was tapped - user wants to see the call
    // The app's CallOverlayManager will handle showing the call screen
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

  /// Handle background message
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
  @pragma('vm:entry-point')
  static Future<void> _showLocalNotification(
    String title,
    String body,
    Map<String, dynamic> data,
    String? smallIcon,
  ) async {
    try {
      // Determine channel and sound based on notification type
      String channelId = 'default_channel';
      String channelName = 'Notifications';
      AndroidNotificationDetails androidDetails;
      
      if (data['type'] == 'CALL_INVITE' || data['type'] == 'incoming_call') {
        channelId = 'call_channel';
        channelName = 'Incoming Calls';
        print('[FCM] DEBUG: Creating CALL channel with system default sound');
        // Use system default ringtone
        androidDetails = AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'Incoming call notifications',
          importance: Importance.max,
          priority: Priority.max,
          sound: const RawResourceAndroidNotificationSound('ringtone'),
          enableVibration: true,
          vibrationPattern: Int64List.fromList([0, 500, 250, 500, 250, 500]),
          playSound: true,
          enableLights: true,
          visibility: NotificationVisibility.public,
          fullScreenIntent: true,
          autoCancel: false,
        );
      } else {
        // Notification sound for other types
        if (data['type'] == 'MESSAGE' || data['type'] == 'new_message') {
          channelId = 'chat_channel';
          channelName = 'Chat Messages';
        } else if (data['type'] == 'FOLLOW' || data['type'] == 'LIKE' || data['type'] == 'COMMENT') {
          channelId = 'interaction_channel';
          channelName = 'Interactions';
        }
        
        androidDetails = AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'Notifications channel',
          importance: Importance.high,
          priority: Priority.high,
          sound: RawResourceAndroidNotificationSound('notification'),
          enableVibration: true,
          playSound: true,
          enableLights: true,
          visibility: NotificationVisibility.public,
        );
      }
      
      print('[FCM] DEBUG: Using channel: $channelId ($channelName)');
      print('[FCM] DEBUG: Sound type: ${data['type'] == 'CALL_INVITE' ? 'System Ringtone' : 'Notification'}');

      const DarwinNotificationDetails iosDetails =
          DarwinNotificationDetails(
        sound: 'default.caf',
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.critical,
      );

      final NotificationDetails notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      // For calls, use fixed notification ID based on caller so they replace each other
      int notificationId;
      if (data['type'] == 'CALL_INVITE' || data['type'] == 'incoming_call') {
        // Extract caller ID from various possible field names
        int callerId = 0;
        String callerName = 'Unknown';
        
        // Try multiple field names that might contain the caller ID
        if (data['fromUserId'] != null) {
          callerId = int.tryParse(data['fromUserId'].toString()) ?? 0;
        } else if (data['actorId'] != null) {
          callerId = int.tryParse(data['actorId'].toString()) ?? 0;
        } else if (data['actorUserId'] != null) {
          callerId = int.tryParse(data['actorUserId'].toString()) ?? 0;
        }
        
        // Try multiple field names for caller name
        callerName = data['actorUsername']?.toString() ?? 
                     data['senderName']?.toString() ?? 
                     data['callerName']?.toString() ?? 
                     'Unknown Caller';
        
        notificationId = 10000 + (callerId % 10000); // Ensure unique but safe ID
        
        print('[FCM] DEBUG: Call data = $data');
        print('[FCM] DEBUG: Extracted callerId=$callerId, callerName=$callerName');
        print('[FCM] DEBUG: Notification ID will be: $notificationId');
        
        if (callerId > 0) {
          _activeCallNotifications[callerId] = {'notificationId': notificationId, 'callerName': callerName};
          print('[FCM] ✅ Storing call notification - ID: $notificationId, Caller: $callerId ($callerName)');
        } else {
          print('[FCM] ⚠️ WARNING: Could not extract valid callerId from data!');
          notificationId = 9999;
        }
      } else {
        // Other notifications use timestamp (can stack)
        notificationId = DateTime.now().millisecond;
      }

      print('[FCM] DEBUG: About to show notification with ID: $notificationId');
      await _localNotifications.show(
        notificationId,
        title,
        body,
        notificationDetails,
        payload: data.toString(),
      );

      print('[FCM] ✅ Local notification shown with sound on channel: $channelId');
    } catch (e) {
      print('[FCM] ❌ Error showing notification: $e');
      print('[FCM] DEBUG: Exception type: ${e.runtimeType}');
    }
  }

  /// Update notification to show missed call status
  @pragma('vm:entry-point')
  static Future<void> updateNotificationToMissedCall(int callerId) async {
    try {
      print('[FCM] 📵 Updating notification to MISSED CALL for caller: $callerId');
      var notifInfo = _activeCallNotifications[callerId];
      
      if (notifInfo == null) {
        print('[FCM] ⚠️ No notification found for caller $callerId');
        return;
      }
      
      int notificationId = notifInfo['notificationId'];
      String callerName = notifInfo['callerName'] ?? 'Unknown';
      
      // Show updated notification for missed call
      final NotificationDetails notificationDetails = NotificationDetails(
        android: AndroidNotificationDetails(
          'missed_calls_channel',
          'Missed Calls',
          channelDescription: 'Notifications for missed calls',
          importance: Importance.high,
          priority: Priority.high,
          sound: RawResourceAndroidNotificationSound('notification'),
          enableVibration: false,
          playSound: false,
          enableLights: true,
          visibility: NotificationVisibility.public,
          autoCancel: true,
        ),
        iOS: const DarwinNotificationDetails(
          sound: 'default.caf',
          presentAlert: true,
          presentBadge: true,
          presentSound: false,
        ),
      );
      
      await _localNotifications.show(
        notificationId,
        '📵 Missed Call',
        'Missed call from $callerName',
        notificationDetails,
      );
      
      print('[FCM] ✅ Notification updated to MISSED CALL - ID: $notificationId');
    } catch (e) {
      print('[FCM] ❌ Error updating notification to missed call: $e');
    }
  }

  /// Cancel/dismiss call notification when call ends
  static Future<void> cancelCallNotification(int callerId) async {
    try {
      print('[FCM] 🔔 Attempting to cancel call notification for caller: $callerId');
      print('[FCM] DEBUG: Active notifications: ${_activeCallNotifications.keys.toList()}');
      
      var notifInfo = _activeCallNotifications[callerId];
      if (notifInfo != null) {
        int notificationId = notifInfo['notificationId'];
        String callerName = notifInfo['callerName'] ?? 'Unknown';
        print('[FCM] 🔔 Cancelling notification ID: $notificationId (caller: $callerId - $callerName)');
        await _localNotifications.cancel(notificationId);
        _activeCallNotifications.remove(callerId);
        print('[FCM] ✅ Call notification cancelled for caller: $callerId');
        print('[FCM] DEBUG: Remaining active notifications: ${_activeCallNotifications.keys.toList()}');
      } else {
        print('[FCM] ⚠️ No notification found for caller: $callerId');
        print('[FCM] DEBUG: Currently tracking: ${_activeCallNotifications.entries.map((e) => '${e.key}->${e.value['notificationId']}').toList()}');
      }
    } catch (e) {
      print('[FCM] ❌ Error cancelling notification: $e');
    }
  }
  
  /// Cancel all call notifications (for emergency cleanup)
  static Future<void> cancelAllCallNotifications() async {
    try {
      print('[FCM] 🔔🔔🔔 cancelAllCallNotifications() CALLED 🔔🔔🔔');
      print('[FCM] DEBUG: Currently tracking ${_activeCallNotifications.length} notifications');
      print('[FCM] DEBUG: Notifications to clear: ${_activeCallNotifications.entries.map((e) => '${e.key}->${e.value['notificationId']}').toList()}');
      
      for (var entry in _activeCallNotifications.entries) {
        int notificationId = entry.value['notificationId'];
        int callerId = entry.key;
        String callerName = entry.value['callerName'] ?? 'Unknown';
        
        print('[FCM] 🔔 Cancelling notification ID: $notificationId (caller: $callerId - $callerName)');
        await _localNotifications.cancel(notificationId);
        print('[FCM] ✅ Cancelled notification ID: $notificationId');
      }
      
      print('[FCM] DEBUG: Clearing map...');
      _activeCallNotifications.clear();
      print('[FCM] ✅ All call notifications cleared - Map is now empty');
      print('[FCM] DEBUG: Active notifications remaining: ${_activeCallNotifications.length}');
    } catch (e) {
      print('[FCM] ❌ Error cancelling all notifications: $e');
      print('[FCM] DEBUG: Exception type: ${e.runtimeType}');
    }
  }

  /// Show missed call notification (when receiver doesn't answer)
  @pragma('vm:entry-point')
  static Future<void> showMissedCallNotification({
    required int callerId,
    required String callerName,
  }) async {
    try {
      print('[FCM] 📵 showMissedCallNotification CALLED for caller: $callerId ($callerName)');
      
      // Fixed notification ID to prevent stacking
      int notificationId = 10000 + (callerId % 10000);
      
      // Store in tracking map
      _activeCallNotifications[callerId] = {
        'notificationId': notificationId,
        'callerName': callerName,
      };
      print('[FCM] ✅ Storing missed call notification - ID: $notificationId, Caller: $callerName');
      
      final NotificationDetails notificationDetails = NotificationDetails(
        android: AndroidNotificationDetails(
          'missed_calls_channel',
          'Missed Calls',
          channelDescription: 'Notifications for missed calls',
          importance: Importance.high,
          priority: Priority.high,
          sound: RawResourceAndroidNotificationSound('notification'),
          enableVibration: false,
          playSound: false,
          enableLights: true,
          visibility: NotificationVisibility.public,
          autoCancel: true,
        ),
        iOS: const DarwinNotificationDetails(
          sound: 'default.caf',
          presentAlert: true,
          presentBadge: true,
          presentSound: false,
        ),
      );
      
      await _localNotifications.show(
        notificationId,
        '📵 Missed Call',
        'Missed call from $callerName',
        notificationDetails,
      );
      
      print('[FCM] ✅ Missed call notification shown - ID: $notificationId');
    } catch (e) {
      print('[FCM] ❌ Error showing missed call notification: $e');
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
