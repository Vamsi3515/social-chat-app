import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';

import '../services/agora_service.dart';
import '../services/call_api.dart';
import '../services/call_signaling_service.dart';
import '../services/api_service.dart';
import '../state/call_state_manager.dart';
import 'dart:async';

class CallScreen extends StatefulWidget {
  final String channelName;
  final int otherUserId;
  final bool isVideo;

  const CallScreen(
      {super.key,
      required this.channelName,
      required this.otherUserId,
      this.isVideo = true});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  AgoraService? _agoraService;
  int _remoteUid = 0;
  bool _joined = false;
  bool _muted = false;
  bool _videoOff = false;
  bool _remoteVideoMuted = false;
  bool _speakerOn = true;
  bool _switchingCamera = false;
  bool _showLocalPrimary = false;
  String? _errorMsg;
  Stopwatch? _callTimer;
  late final ValueNotifier<Duration> _callDuration;
  StreamSubscription<Map<String, dynamic>>? _endSub;
  StreamSubscription<Map<String, dynamic>>? _acceptSub;
  StreamSubscription<Map<String, dynamic>>? _rejectSub;
  int _myUserId = 0;
  int _callerId = 0;
  int _calleeId = 0;
  VoidCallback? _cmListener;

  @override
  void initState() {
    super.initState();
    _callDuration = ValueNotifier(Duration.zero);
    _endSub = CallSignalingService().onEnd.listen((payload) {
      final ch = payload['channelName'] as String?;
      if (ch == widget.channelName) {
        // remote ended: update local UI cleanup (signaling handler already updates CallStateManager)
        _cleanupAfterRemoteEnd();
      }
    });
    // Determine role (caller vs callee) from channel name: chat_{caller}_{callee}
    ApiService.getUserId().then((id) {
      _myUserId = id ?? 0;
      try {
        final parts = widget.channelName.split('_');
        if (parts.length >= 3) {
          _callerId = int.tryParse(parts[1]) ?? 0;
          _calleeId = int.tryParse(parts[2]) ?? 0;
        }
      } catch (_) {}

      if (_myUserId != 0 && _myUserId == _callerId) {
        // I'm the caller: send CALL_INVITE and wait for accept/reject
        _startCallerFlow();
      } else {
        // I'm the callee or unknown: do not start Agora here. Wait for CallState to become `inCall`.
      }
    }).catchError((_) {
      // Fallback: do nothing; CallStateManager will control Agora lifecycle.
    });

    // Register a listener to CallStateManager so UI can attach to the AgoraService
    try {
      final cm = CallStateManager();
      _cmListener = () {
        final nowCmService = cm.agoraService;
        if (_agoraService == null && nowCmService != null) {
          _agoraService = nowCmService;
          _agoraService!.onRemoteUid.listen((remoteUid) {
            setState(() => _remoteUid = remoteUid);
          });
          _agoraService!.onRemoteVideoMuted.listen((muted) {
            setState(() => _remoteVideoMuted = muted);
          });
          setState(() {
            _joined = cm.isAgoraJoined;
            _errorMsg = null;
          });
          _callTimer = Stopwatch()..start();
          _startTimerTicker();
        }

        if (cm.currentState == CallState.ended) {
          setState(() => _joined = false);
        }
      };
      cm.addListener(_cmListener!);
      // If already available, attach immediately
      if (cm.agoraService != null) {
        _agoraService = cm.agoraService;
        _agoraService!.onRemoteUid.listen((remoteUid) {
          setState(() => _remoteUid = remoteUid);
        });
        _agoraService!.onRemoteVideoMuted.listen((muted) {
          setState(() => _remoteVideoMuted = muted);
        });
        _joined = cm.isAgoraJoined;
        _callTimer = Stopwatch()..start();
        _startTimerTicker();
      }
    } catch (_) {}
  }

  Future<void> _startCall() async {
    try {
      final permissions = widget.isVideo
          ? [Permission.camera, Permission.microphone]
          : [Permission.microphone];

      for (final p in permissions) {
        if (!await p.request().isGranted) {
          setState(() => _errorMsg = 'Permission denied: ${p.toString()}');
          return;
        }
      }

      // Agora lifecycle moved to CallStateManager. UI reads the AgoraService from there.
      // Wait for CallStateManager to initialize/join and then attach listeners.
      // Listener registration moved to initState so UI always reacts to state changes.
    } catch (e) {
      setState(() => _errorMsg = 'Call failed: $e');
    }
  }

  void _startCallerFlow() {
    // Send CALL_INVITE
    try {
      CallSignalingService().sendCallInvite(
          fromUserId: _myUserId,
          toUserId: _calleeId,
          channelName: widget.channelName,
          isVideo: widget.isVideo);
    } catch (e) {
      print('[CallScreen] failed to send invite: $e');
    }

    // Listen for accept/reject
    _acceptSub = CallSignalingService().onAccept.listen((payload) async {
      print(
          '[CallScreen] onAccept received payload=$payload channel=${widget.channelName}');
      try {
        final ch = payload['channelName'] as String? ?? '';
        if (ch == widget.channelName) {
          // Signaling will update CallStateManager to inCall. Just cancel listeners here.
          _acceptSub?.cancel();
          _rejectSub?.cancel();
        }
      } catch (e) {}
    });

    _rejectSub = CallSignalingService().onReject.listen((payload) {
      print(
          '[CallScreen] onReject received payload=$payload channel=${widget.channelName}');
      try {
        final ch = payload['channelName'] as String? ?? '';
        if (ch == widget.channelName) {
          _acceptSub?.cancel();
          _rejectSub?.cancel();
          // CallStateManager will transition to ended; UI will react via global listener.
        }
      } catch (e) {}
    });
  }

  void _startTimerTicker() {
    Future.doWhile(() async {
      if (_callTimer == null || !_callTimer!.isRunning) return false;
      await Future.delayed(const Duration(seconds: 1));

      // Only update if widget is still mounted and ValueNotifier not disposed
      if (mounted && !_callDuration.hasListeners) {
        // Widget is disposed, stop the timer
        _callTimer?.stop();
        return false;
      }

      if (mounted) {
        try {
          _callDuration.value = _callTimer!.elapsed;
        } catch (e) {
          // ValueNotifier was disposed
          return false;
        }
      }
      return true;
    });
  }

  Future<void> _endCall() async {
    _callTimer?.stop();
    try {
      CallSignalingService().sendCallEnd(
          fromUserId: _myUserId,
          toUserId: widget.otherUserId,
          channelName: widget.channelName);
    } catch (_) {}

    // Update global state only; UI will react to CallStateManager changes.
    try {
      CallStateManager().endCall();
    } catch (_) {}

    // Subscriptions canceled; Agora cleanup is performed by CallStateManager.
    _acceptSub?.cancel();
    _rejectSub?.cancel();
  }

  // Cleanup when remote signals CALL_END. Do not send signaling back or change CallState.
  void _cleanupAfterRemoteEnd() {
    try {
      _callTimer?.stop();
    } catch (_) {}
    // Agora cleanup will be handled by CallStateManager when state transitioned to ended.
    try {
      _acceptSub?.cancel();
      _rejectSub?.cancel();
    } catch (_) {}
  }

  Future<void> _toggleMute() async {
    if (_agoraService?.engine != null) {
      setState(() => _muted = !_muted);
      await _agoraService!.engine!.muteLocalAudioStream(_muted);
    }
  }

  Future<void> _toggleVideo() async {
    if (_agoraService?.engine != null) {
      setState(() => _videoOff = !_videoOff);
      await _agoraService!.engine!.muteLocalVideoStream(_videoOff);
      // When local video is muted, also stop publishing the camera track so the remote sees it as off.
      await _agoraService!.engine!.enableLocalVideo(!_videoOff);
    }
  }

  Future<void> _switchCamera() async {
    if (_agoraService?.engine != null && !_switchingCamera) {
      setState(() => _switchingCamera = true);
      await _agoraService!.engine!.switchCamera();
      setState(() => _switchingCamera = false);
    }
  }

  void _togglePrimary() {
    setState(() => _showLocalPrimary = !_showLocalPrimary);
  }

  Widget _buildPrimaryVideo() {
    final isPrimaryLocal = _showLocalPrimary || _remoteUid == 0;
    if (_agoraService?.engine == null) {
      return const Center(child: Text('Initializing...'));
    }

    if (isPrimaryLocal) {
      return AgoraVideoView(
        controller: VideoViewController(
          rtcEngine: _agoraService!.engine!,
          canvas: const VideoCanvas(uid: 0),
        ),
      );
    }

    if (_remoteUid != 0) {
      return AgoraVideoView(
        controller: VideoViewController.remote(
          rtcEngine: _agoraService!.engine!,
          canvas: VideoCanvas(uid: _remoteUid),
          connection: RtcConnection(channelId: widget.channelName),
        ),
      );
    }

    if (_remoteVideoMuted) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Text(
            'Remote video off',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    return const Center(child: Text('Waiting for remote...'));
  }

  Widget _buildSecondaryVideo() {
    final isPrimaryLocal = _showLocalPrimary || _remoteUid == 0;
    if (_agoraService?.engine == null) {
      return Container(color: Colors.black12);
    }

    // Secondary shows the opposite of primary when possible
    if (isPrimaryLocal) {
      // Secondary should be remote view if available, otherwise placeholder
      if (_remoteUid != 0) {
        return AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: _agoraService!.engine!,
            canvas: VideoCanvas(uid: _remoteUid),
            connection: RtcConnection(channelId: widget.channelName),
          ),
        );
      }
      if (_remoteVideoMuted) {
        return Container(
          color: Colors.black,
          child: const Center(
            child: Text(
              'Remote video off',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        );
      }
      return Container(
        color: Colors.black,
        child: const Center(
          child: Text(
            'Waiting...',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      );
    } else {
      // Primary is remote; secondary shows local preview
      return AgoraVideoView(
        controller: VideoViewController(
          rtcEngine: _agoraService!.engine!,
          canvas: const VideoCanvas(uid: 0),
        ),
      );
    }
  }

  @override
  void dispose() {
    _callTimer?.stop();
    _callDuration.dispose();
    // Agora is managed by CallStateManager; only cancel local refs/subscriptions here.
    _endSub?.cancel();
    try {
      final cm = CallStateManager();
      if (_cmListener != null) cm.removeListener(_cmListener!);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Call'),
        actions: [
          ValueListenableBuilder<Duration>(
            valueListenable: _callDuration,
            builder: (context, duration, _) {
              final min =
                  duration.inMinutes.remainder(60).toString().padLeft(2, '0');
              final sec =
                  duration.inSeconds.remainder(60).toString().padLeft(2, '0');
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('$min:$sec',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              );
            },
          ),
        ],
      ),
      body: _errorMsg != null
          ? Center(
              child:
                  Text(_errorMsg!, style: const TextStyle(color: Colors.red)))
          : _joined
              ? Column(
                  children: [
                    Expanded(
                      child: widget.isVideo
                          ? Stack(
                              children: [
                                Positioned.fill(child: _buildPrimaryVideo()),
                                Positioned(
                                  top: 12,
                                  left: 12,
                                  child: GestureDetector(
                                    onTap: _togglePrimary,
                                    child: AbsorbPointer(
                                      absorbing: _switchingCamera,
                                      child: SizedBox(
                                        width: 120,
                                        height: 160,
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: _buildSecondaryVideo(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Center(
                              child: Text(widget.isVideo
                                  ? 'Video Call'
                                  : 'Audio Call')),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            icon: Icon(_muted ? Icons.mic_off : Icons.mic,
                                color: _muted ? Colors.red : Colors.green),
                            onPressed: _toggleMute,
                            tooltip: _muted ? 'Unmute' : 'Mute',
                          ),
                          if (widget.isVideo)
                            IconButton(
                              icon: Icon(
                                  _videoOff
                                      ? Icons.videocam_off
                                      : Icons.videocam,
                                  color: _videoOff ? Colors.red : Colors.green),
                              onPressed: _toggleVideo,
                              tooltip: _videoOff
                                  ? 'Turn Video On'
                                  : 'Turn Video Off',
                            ),
                          if (widget.isVideo)
                            IconButton(
                              icon: const Icon(Icons.cameraswitch,
                                  color: Colors.blue),
                              onPressed: _switchCamera,
                              tooltip: 'Switch Camera',
                            ),
                          IconButton(
                            icon: const Icon(Icons.call_end, color: Colors.red),
                            onPressed: _endCall,
                            tooltip: 'End Call',
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : const Center(child: CircularProgressIndicator()),
    );
  }
}
