import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/agora_service.dart';
import '../services/call_signaling_service_v2.dart';

/// Legacy ChangeNotifier wrapper around CallSignalingService
/// 
/// This bridges the old UI code (which uses CallStateManager via provider)
/// with the new proper CallSignalingService.
/// 
/// Architecture:
/// - CallSignalingService handles all signaling state machine logic
/// - CallStateManager (this class) adapts it for ChangeNotifier listeners
/// - UI listens to this for state changes
/// - Agora lifecycle is managed separately
class CallStateManager extends ChangeNotifier {
  static final CallStateManager _instance = CallStateManager._internal();
  factory CallStateManager() => _instance;
  CallStateManager._internal() {
    _setupSignalingListener();
  }

  final CallSignalingService _signalingService = CallSignalingService();

  // Expose signaling service state as properties
  CallState get currentState => _signalingService.currentState;
  Map<String, dynamic>? get activeCallPayload => _signalingService.currentCallData;

  // Agora management
  AgoraService? _agoraService;
  bool _agoraJoined = false;

  AgoraService? get agoraService => _agoraService;
  bool get isAgoraJoined => _agoraJoined;

  /// Setup listener to update when signaling service state changes
  void _setupSignalingListener() {
    _signalingService.addListener(_onSignalingStateChange);
  }

  void _onSignalingStateChange() {
    print('[CallStateManager] Signaling state changed to: ${_signalingService.currentState}');
    
    // Handle state transitions
    switch (_signalingService.currentState) {
      case CallState.idle:
        _cleanupAgora();
        break;
      case CallState.outgoing:
        // Just wait, don't start Agora yet
        break;
      case CallState.incoming:
        // Just wait for user to accept
        break;
      case CallState.inCall:
        // Start Agora when entering call
        _initAgoraIfNeeded();
        break;
      case CallState.ended:
        // Clean up Agora when call ends
        _cleanupAgora();
        break;
    }
    
    // Notify UI
    notifyListeners();
  }

  /// Initialize Agora when call is accepted
  void _initAgoraIfNeeded() {
    if (_agoraService != null) {
      print('[CallStateManager] Agora already initialized');
      return;
    }

    final callData = _signalingService.currentCallData;
    if (callData == null) {
      print('[CallStateManager] No call data available for Agora init');
      return;
    }

    print('[CallStateManager] Initializing Agora...');
    
    _initAgoraForPayload(callData);
  }

  Future<void> _initAgoraForPayload(Map<String, dynamic> payload) async {
    try {
      // Request permissions
      await _requestPermissions();

      final channelName = payload['channelId']?.toString() ?? payload['channel']?.toString() ?? '';
      final isVideo = payload['isVideo'] as bool? ?? true;

      if (channelName.isEmpty) {
        throw Exception('Missing channel name');
      }

      print('[CallStateManager] Creating AgoraService for channel: $channelName');
      
      _agoraService = AgoraService(
        channelName: channelName,
        isVideo: isVideo,
      );

      await _agoraService!.initialize();
      await _agoraService!.joinChannel();
      
      _agoraJoined = true;
      print('[CallStateManager] ✓ Agora initialized and joined');
      notifyListeners();
    } catch (e) {
      print('[CallStateManager] Error initializing Agora: $e');
      // End call if Agora fails
      await _signalingService.endCall();
    }
  }

  Future<void> _requestPermissions() async {
    final audioStatus = await Permission.microphone.request();
    if (!audioStatus.isGranted) {
      throw Exception('Microphone permission denied');
    }

    // Request camera permission for video calls
    if (_agoraService?.isVideo ?? false) {
      final cameraStatus = await Permission.camera.request();
      if (!cameraStatus.isGranted) {
        throw Exception('Camera permission denied');
      }
    }
  }

  void _cleanupAgora() {
    print('[CallStateManager] Cleaning up Agora...');
    if (_agoraService != null) {
      try {
        _agoraService?.leaveChannel();
        _agoraService?.dispose();
      } catch (e) {
        print('[CallStateManager] Error cleaning up Agora: $e');
      }
      _agoraService = null;
      _agoraJoined = false;
    }
    notifyListeners();
  }

  // ============ LEGACY METHODS FOR UI COMPATIBILITY ============

  /// Legacy: Indicate outgoing call (handled by initiateCall now)
  void setOutgoingCall(Map<String, dynamic>? payload) {
    print('[CallStateManager] [LEGACY] setOutgoingCall');
    // This is now handled by CallSignalingService.initiateCall()
  }

  /// Legacy: Indicate incoming call (handled by signaling service)
  void setIncomingCall(Map<String, dynamic>? payload) {
    print('[CallStateManager] [LEGACY] setIncomingCall');
    // This is now handled automatically when CALL_INVITE is received
  }

  /// Legacy: Indicate in-call (handled automatically)
  void setInCall(Map<String, dynamic>? payload) {
    print('[CallStateManager] [LEGACY] setInCall');
    // This is now handled automatically when call is accepted
  }

  /// End call (triggers signaling service)
  void endCall() {
    print('[CallStateManager] Ending call...');
    _signalingService.endCall();
  }

  /// Reset state
  void reset() {
    print('[CallStateManager] Resetting...');
    _cleanupAgora();
    _signalingService.reset();
    notifyListeners();
  }

  @override
  void dispose() {
    _signalingService.removeListener(_onSignalingStateChange);
    _cleanupAgora();
    super.dispose();
  }
}
