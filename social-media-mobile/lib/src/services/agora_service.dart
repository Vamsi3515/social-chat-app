import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';

class AgoraService {
  // Switch camera (front/rear)
  Future<void> switchCamera() async {
    if (_engine != null) {
      await _engine!.switchCamera();
    }
  }

  // Mute/unmute local audio
  Future<void> muteLocalAudio(bool mute) async {
    if (_engine != null) {
      await _engine!.muteLocalAudioStream(mute);
    }
  }

  // Mute/unmute local video
  Future<void> muteLocalVideo(bool mute) async {
    if (_engine != null) {
      await _engine!.muteLocalVideoStream(mute);
    }
  }

  final String appId;
  RtcEngine? _engine;
  RtcEngine? get engine => _engine;

  final StreamController<int> _remoteUidController =
      StreamController.broadcast();
  Stream<int> get onRemoteUid => _remoteUidController.stream;

  AgoraService(this.appId);

  Future<void> initialize() async {
    _engine = createAgoraRtcEngine();
    await _engine!.initialize(RtcEngineContext(appId: appId));

    _engine!.registerEventHandler(RtcEngineEventHandler(
      onUserJoined: (connection, remoteUid, elapsed) {
        _remoteUidController.add(remoteUid);
      },
      onUserOffline: (connection, remoteUid, reason) {
        _remoteUidController.add(0);
      },
    ));
  }

  Future<void> joinChannel({
    required String token,
    required String channelName,
    required int uid,
    bool isVideo = true,
  }) async {
    if (_engine == null) await initialize();

    if (isVideo) {
      await _engine!.enableVideo();
      await _engine!.startPreview();
      await _engine!.muteLocalVideoStream(false);
    } else {
      // Audio-only call
      await _engine!.disableVideo(); // Disable video for audio-only calls
      await _engine!.enableAudio();
      await _engine!
          .muteLocalAudioStream(false); // Unmute audio so we can transmit
    }

    // Configure channel options
    final channelOptions = ChannelMediaOptions(
      autoSubscribeAudio: true,
      autoSubscribeVideo: isVideo,
      publishMicrophoneTrack: !isVideo || true, // Always publish audio
      publishCameraTrack: isVideo,
    );

    await _engine!.joinChannel(
      token: token,
      channelId: channelName,
      uid: uid,
      options: channelOptions,
    );
  }

  Future<void> leaveChannel() async {
    if (_engine == null) return;
    await _engine!.leaveChannel();
    try {
      await _engine!.stopPreview();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await leaveChannel();
    await _remoteUidController.close();
    if (_engine != null) {
      await _engine!.release();
      _engine = null;
    }
  }
}
