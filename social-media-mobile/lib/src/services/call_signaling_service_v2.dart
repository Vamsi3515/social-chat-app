import 'dart:async';
import 'package:flutter/foundation.dart';
import '../services/chat_websocket_service.dart';
import '../services/call_api.dart';

/// Call states following a proper state machine
enum CallState { 
  idle,           // No call active
  outgoing,       // Waiting for receiver to accept (caller side)
  incoming,       // Waiting for user to accept (receiver side)
  inCall,         // Both users in the call (connected to Agora)
  ended           // Call ended/rejected/missed
}

/// Proper call signaling service with state machine
/// 
/// Responsibilities:
/// 1. Maintain call state independently of UI
/// 2. Listen to WebSocket signaling events
/// 3. Send call events (invite, accept, reject, end)
/// 4. Notify listeners of state changes
/// 5. Store active call information
class CallSignalingService with ChangeNotifier {
  static final CallSignalingService _instance = CallSignalingService._internal();
  factory CallSignalingService() => _instance;
  
  CallSignalingService._internal() {
    print('[CallSignalingService] Initializing...');
    _initializeWebSocketListener();
  }

  // State management
  CallState _currentState = CallState.idle;
  Map<String, dynamic>? _currentCallData;
  StreamSubscription? _notificationSubscription;

  CallState get currentState => _currentState;
  Map<String, dynamic>? get currentCallData => _currentCallData;

  /// Initialize WebSocket listener for call signaling events
  void _initializeWebSocketListener() {
    final chatWs = ChatWebSocketService();
    
    // If already connected, subscribe immediately
    if (chatWs.isConnected) {
      _subscribeToCallEvents();
    } else {
      // Wait for connection and then subscribe
      _waitForWebSocketConnection();
    }
  }

  /// Wait for WebSocket to connect, then subscribe
  void _waitForWebSocketConnection() {
    final chatWs = ChatWebSocketService();
    
    // Listen for connection status changes
    void checkConnection() {
      if (chatWs.isConnected) {
        print('[CallSignalingService] WebSocket connected, subscribing to call events');
        _subscribeToCallEvents();
      } else {
        // Try again in 500ms
        Future.delayed(const Duration(milliseconds: 500), checkConnection);
      }
    }
    
    checkConnection();
  }

  /// Subscribe to WebSocket notification events and handle call signals
  void _subscribeToCallEvents() {
    final chatWs = ChatWebSocketService();
    
    _notificationSubscription = chatWs.notificationStream?.listen(
      (notification) {
        _handleSignalingEvent(notification);
      },
      onError: (error) {
        print('[CallSignalingService] Error in notification stream: $error');
      },
      onDone: () {
        print('[CallSignalingService] Notification stream closed, will resubscribe on reconnect');
        _notificationSubscription = null;
        Future.delayed(const Duration(seconds: 2), _subscribeToCallEvents);
      },
    );
  }

  /// Handle incoming signaling events from WebSocket
  void _handleSignalingEvent(Map<String, dynamic> notification) {
    try {
      final type = notification['type'] as String? ?? '';
      final payload = (notification['payload'] is Map<String, dynamic>)
          ? notification['payload'] as Map<String, dynamic>
          : <String, dynamic>{};

      print('[CallSignalingService] Event: $type | State: $_currentState | Payload: $payload');

      switch (type) {
        case 'CALL_INVITE':
          _handleCallInvite(payload);
          break;
        case 'CALL_ACCEPT':
          _handleCallAccept(payload);
          break;
        case 'CALL_REJECT':
          _handleCallReject(payload);
          break;
        case 'CALL_END':
          _handleCallEnd(payload);
          break;
        default:
          print('[CallSignalingService] Unknown event type: $type');
      }
    } catch (e, stackTrace) {
      print('[CallSignalingService] Error handling signaling event: $e');
      print('[CallSignalingService] StackTrace: $stackTrace');
    }
  }

  /// Handle incoming call invite
  void _handleCallInvite(Map<String, dynamic> payload) {
    // Only accept invite if idle
    if (_currentState != CallState.idle) {
      print('[CallSignalingService] Ignored CALL_INVITE: not in idle state');
      return;
    }

    print('[CallSignalingService] Received CALL_INVITE from ${payload['fromUserId']}');
    _setState(CallState.incoming, payload);
  }

  /// Handle call accept (receiver accepted our call)
  void _handleCallAccept(Map<String, dynamic> payload) {
    // Only transition if we're calling
    if (_currentState != CallState.outgoing) {
      print('[CallSignalingService] Ignored CALL_ACCEPT: not in outgoing state');
      return;
    }

    print('[CallSignalingService] Call accepted by ${payload['fromUserId']}');
    // Store the call data and transition to in-call
    _currentCallData = _mergeCallData(_currentCallData, payload);
    _setState(CallState.inCall, _currentCallData);
  }

  /// Handle call reject (receiver rejected our call)
  void _handleCallReject(Map<String, dynamic> payload) {
    if (_currentState != CallState.outgoing) {
      print('[CallSignalingService] Ignored CALL_REJECT: not in outgoing state');
      return;
    }

    print('[CallSignalingService] Call rejected by ${payload['fromUserId']}');
    _setState(CallState.ended, payload);
  }

  /// Handle call end (remote user ended call)
  void _handleCallEnd(Map<String, dynamic> payload) {
    if (_currentState == CallState.idle || _currentState == CallState.ended) {
      return;
    }

    print('[CallSignalingService] Remote user ended call');
    _setState(CallState.ended, payload);
  }

  /// Update state and notify listeners
  void _setState(CallState newState, Map<String, dynamic>? data) {
    final oldState = _currentState;
    _currentState = newState;
    _currentCallData = data;
    
    print('[CallSignalingService] State transition: $oldState -> $newState');
    notifyListeners();
  }

  /// Merge two call data maps
  Map<String, dynamic> _mergeCallData(
    Map<String, dynamic>? existing,
    Map<String, dynamic> update,
  ) {
    return {...?existing, ...update};
  }

  // ============ CALL ACTION METHODS ============

  /// Initiate an outgoing call
  Future<void> initiateCall({
    required int toUserId,
    required int channelId,
    required bool isVideo,
  }) async {
    try {
      if (_currentState != CallState.idle) {
        throw Exception('Cannot initiate call: already in call state');
      }

      final callData = {
        'toUserId': toUserId,
        'channelId': channelId,
        'isVideo': isVideo,
      };

      print('[CallSignalingService] Initiating call to user $toUserId');
      
      // Send invite through WebSocket
      await CallAPI().sendCallInvite(toUserId: toUserId, payload: callData);
      
      // Update state to outgoing
      _setState(CallState.outgoing, callData);
      
      // Set timeout: if not accepted within 30 seconds, end call
      _setOutgoingTimeout();
    } catch (e) {
      print('[CallSignalingService] Error initiating call: $e');
      _setState(CallState.ended, null);
      rethrow;
    }
  }

  /// Accept an incoming call
  Future<void> acceptCall() async {
    try {
      if (_currentState != CallState.incoming) {
        throw Exception('Cannot accept: not in incoming state');
      }

      final fromUserId = _currentCallData?['fromUserId'] as int?;
      final isVideo = _currentCallData?['isVideo'] as bool? ?? true;
      if (fromUserId == null) {
        throw Exception('Cannot accept: missing fromUserId');
      }

      print('[CallSignalingService] Accepting call from user $fromUserId with isVideo=$isVideo');
      
      // Send accept through WebSocket with isVideo flag
      await CallAPI().sendCallAccept(toUserId: fromUserId, isVideo: isVideo);
      
      // Update state to in-call
      _setState(CallState.inCall, _currentCallData);
    } catch (e) {
      print('[CallSignalingService] Error accepting call: $e');
      rethrow;
    }
  }

  /// Reject an incoming call
  Future<void> rejectCall() async {
    try {
      if (_currentState != CallState.incoming) {
        throw Exception('Cannot reject: not in incoming state');
      }

      final fromUserId = _currentCallData?['fromUserId'] as int?;
      if (fromUserId == null) {
        throw Exception('Cannot reject: missing fromUserId');
      }

      print('[CallSignalingService] Rejecting call from user $fromUserId');
      
      // Send reject through WebSocket
      await CallAPI().sendCallReject(toUserId: fromUserId);
      
      // Update state to ended
      _setState(CallState.ended, null);
    } catch (e) {
      print('[CallSignalingService] Error rejecting call: $e');
      rethrow;
    }
  }

  /// End the current call
  Future<void> endCall() async {
    try {
      if (_currentState == CallState.idle || _currentState == CallState.ended) {
        print('[CallSignalingService] Already idle/ended, skipping endCall');
        return;
      }

      // Determine who to notify
      final remoteUserId = _currentState == CallState.outgoing
          ? _currentCallData?['toUserId'] as int?
          : _currentCallData?['fromUserId'] as int?;

      if (remoteUserId != null) {
        print('[CallSignalingService] Ending call with user $remoteUserId');
        await CallAPI().sendCallEnd(toUserId: remoteUserId);
      }

      // Update state to ended
      _setState(CallState.ended, null);
    } catch (e) {
      print('[CallSignalingService] Error ending call: $e');
      // Still end locally even if send fails
      _setState(CallState.ended, null);
    }
  }

  /// Reset state to idle (after UI has handled the call)
  void reset() {
    print('[CallSignalingService] Resetting to idle');
    _currentState = CallState.idle;
    _currentCallData = null;
    notifyListeners();
  }

  // ============ HELPERS ============

  Timer? _outgoingTimeout;

  void _setOutgoingTimeout() {
    _outgoingTimeout?.cancel();
    _outgoingTimeout = Timer(const Duration(seconds: 30), () {
      if (_currentState == CallState.outgoing) {
        print('[CallSignalingService] Outgoing call timeout - ending call');
        endCall();
      }
    });
  }

  void _clearOutgoingTimeout() {
    _outgoingTimeout?.cancel();
    _outgoingTimeout = null;
  }

  @override
  void dispose() {
    _clearOutgoingTimeout();
    _notificationSubscription?.cancel();
    super.dispose();
  }
}
