import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';

import '../services/agora_service.dart';
import '../services/call_api.dart';

class CallScreen extends StatefulWidget {
  final String channelName;
  final int otherUserId;
  final bool isVideo;

  const CallScreen({super.key, required this.channelName, required this.otherUserId, this.isVideo = true});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  AgoraService? _agoraService;
  int _remoteUid = 0;
  bool _joined = false;
  bool _muted = false;
  bool _videoOff = false;
  bool _speakerOn = true;
  bool _switchingCamera = false;
  String? _errorMsg;
  Stopwatch? _callTimer;
  late final ValueNotifier<Duration> _callDuration;

  @override
  void initState() {
    super.initState();
    _callDuration = ValueNotifier(Duration.zero);
    _startCall();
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

      // Request token from backend
      final uid = DateTime.now().millisecondsSinceEpoch.remainder(100000);
      final tokenResp = await CallApi.fetchAgoraToken(widget.channelName, uid);
      if (tokenResp == null) {
        setState(() => _errorMsg = 'Failed to fetch Agora token.');
        return;
      }

      final appId = tokenResp['appId'] as String? ?? '';
      final token = tokenResp['token'] as String? ?? '';

      _agoraService = AgoraService(appId);
      await _agoraService!.initialize();

      _agoraService!.onRemoteUid.listen((remoteUid) {
        setState(() {
          _remoteUid = remoteUid;
        });
      });

      await _agoraService!.joinChannel(token: token, channelName: widget.channelName, uid: uid, isVideo: widget.isVideo);
      setState(() {
        _joined = true;
        _errorMsg = null;
      });
      _callTimer = Stopwatch()..start();
      _startTimerTicker();

      // Log call started
      await CallApi.logCall({
        // Do NOT set 'callerId', let backend set it from JWT
        'calleeId': widget.otherUserId,
        'type': widget.isVideo ? 'video' : 'audio',
        'status': 'started',
        'channel': widget.channelName,
      });
    } catch (e) {
      setState(() => _errorMsg = 'Call failed: $e');
    }
  }

  void _startTimerTicker() {
    Future.doWhile(() async {
      if (_callTimer == null || !_callTimer!.isRunning) return false;
      await Future.delayed(const Duration(seconds: 1));
      _callDuration.value = _callTimer!.elapsed;
      return true;
    });
  }

  Future<void> _endCall() async {
    _callTimer?.stop();
    // Log call ended
    await CallApi.logCall({
      'status': 'ended',
      'channel': widget.channelName,
    });
    await _agoraService?.leaveChannel();
    await _agoraService?.dispose();
    if (mounted) Navigator.of(context).pop();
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
    }
  }

  Future<void> _switchCamera() async {
    if (_agoraService?.engine != null && !_switchingCamera) {
      setState(() => _switchingCamera = true);
      await _agoraService!.engine!.switchCamera();
      setState(() => _switchingCamera = false);
    }
  }

  @override
  void dispose() {
    _callTimer?.stop();
    _callDuration.dispose();
    _agoraService?.dispose();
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
              final min = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
              final sec = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('$min:$sec', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              );
            },
          ),
        ],
      ),
      body: _errorMsg != null
          ? Center(child: Text(_errorMsg!, style: const TextStyle(color: Colors.red)))
          : _joined
              ? Column(
                  children: [
                    Expanded(
                      child: widget.isVideo
                          ? Stack(
                              children: [
                                if (_remoteUid != 0 && _agoraService?.engine != null)
                                  AgoraVideoView(
                                    controller: VideoViewController.remote(
                                      rtcEngine: _agoraService!.engine!,
                                      canvas: VideoCanvas(uid: _remoteUid),
                                      connection: RtcConnection(channelId: widget.channelName),
                                    ),
                                  )
                                else
                                  const Center(child: Text('Waiting for remote...')),
                                Align(
                                  alignment: Alignment.topLeft,
                                  child: SizedBox(
                                    width: 120,
                                    height: 160,
                                    child: GestureDetector(
                                      onTap: _switchCamera,
                                      child: AbsorbPointer(
                                        absorbing: _switchingCamera,
                                        child: AgoraVideoView(
                                          controller: VideoViewController(
                                            rtcEngine: _agoraService!.engine!,
                                            canvas: const VideoCanvas(uid: 0),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Center(child: Text(widget.isVideo ? 'Video Call' : 'Audio Call') ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            icon: Icon(_muted ? Icons.mic_off : Icons.mic, color: _muted ? Colors.red : Colors.green),
                            onPressed: _toggleMute,
                            tooltip: _muted ? 'Unmute' : 'Mute',
                          ),
                          if (widget.isVideo)
                            IconButton(
                              icon: Icon(_videoOff ? Icons.videocam_off : Icons.videocam, color: _videoOff ? Colors.red : Colors.green),
                              onPressed: _toggleVideo,
                              tooltip: _videoOff ? 'Turn Video On' : 'Turn Video Off',
                            ),
                          if (widget.isVideo)
                            IconButton(
                              icon: const Icon(Icons.cameraswitch, color: Colors.blue),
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
                    )
                  ],
                )
              : const Center(child: CircularProgressIndicator()),
    );
  }
}
