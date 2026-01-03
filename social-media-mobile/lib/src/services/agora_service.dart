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

    // Configure audio profile for communication (calls)
    print('[AgoraService] 🎵 Setting audio profile to communicationDefault');
    try {
      await _engine!.setAudioProfile(
        AudioProfile.communicationDefault,
      );
      print('[AgoraService] ✅ Audio profile set to communicationDefault');
    } catch (e) {
      print('[AgoraService] ⚠️ setAudioProfile error: $e');
    }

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

    print(
        '[AgoraService] 🎵 joinChannel START: channel=$channelName isVideo=$isVideo uid=$uid');

    // Enable audio for all calls (video AND audio-only)
    print('[AgoraService] 🎵 enableAudio() called');
    await _engine!.enableAudio();

    if (isVideo) {
      print('[AgoraService] 🎥 enableVideo() called');
      await _engine!.enableVideo();
      await _engine!.startPreview();
      await _engine!.muteLocalVideoStream(false);
    } else {
      // Audio-only call - disable video
      print('[AgoraService] 🎵 disableVideo() called (audio-only call)');
      await _engine!.disableVideo();
    }

    // Configure channel options
    final channelOptions = ChannelMediaOptions(
      autoSubscribeAudio: true,
      autoSubscribeVideo: isVideo,
      publishMicrophoneTrack: true, // Always publish audio
      publishCameraTrack: isVideo,
      clientRoleType: ClientRoleType
          .clientRoleBroadcaster, // Ensure can both send and receive
    );

    print(
        '[AgoraService] 🎵 About to call joinChannel with token, channelId=$channelName');
    await _engine!.joinChannel(
      token: token,
      channelId: channelName,
      uid: uid,
      options: channelOptions,
    );

    print(
        '[AgoraService] 🎵 joinChannel completed, waiting 200ms for channel join callback...');
    // Wait significantly longer to ensure channel join callback has definitely fired
    // and audio track is fully initialized
    await Future.delayed(Duration(milliseconds: 200));

    print('[AgoraService] 🎵 Enabling audio focus for this app');
    try {
      // Try to set audio mode to communication/phone for better audio handling
      await _engine!.setAudioScenario(AudioScenario.chatroom);
      print('[AgoraService] ✅ Audio scenario set to chatroom');
    } catch (e) {
      print('[AgoraService] ⚠️ setAudioScenario error: $e');
    }

    print(
        '[AgoraService] 🎵 Setting audio route mode to default (allow routing)');
    try {
      // Set audio route to default - allows automatic routing (speaker when video, earpiece when audio-only)
      await _engine!.setDefaultAudioRouteToSpeakerphone(false);
      print('[AgoraService] ✅ Audio route set to allow routing');
    } catch (e) {
      print('[AgoraService] ⚠️ setDefaultAudioRouteToSpeakerphone error: $e');
    }

    print(
        '[AgoraService] 🎵 muteLocalAudioStream(false) - unmuting microphone');
    await _engine!.muteLocalAudioStream(false); // Unmute microphone input

    print('[AgoraService] 🎵 Waiting 100ms for mute to take effect...');
    await Future.delayed(Duration(milliseconds: 100));

    print(
        '[AgoraService] 🎵 muteAllRemoteAudioStreams(false) - enabling remote audio');
    await _engine!
        .muteAllRemoteAudioStreams(false); // Enable receiving remote audio

    print(
        '[AgoraService] ✅ joinChannel COMPLETE: audio unmuted, remote audio enabled');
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
