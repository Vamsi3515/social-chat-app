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
    // ✅ FIX 5: Guard against double initialization
    if (_engine != null) {
      print('[AgoraService] ℹ️ Engine already initialized, skipping init');
      return;
    }

    _engine = createAgoraRtcEngine();
    await _engine!.initialize(RtcEngineContext(appId: appId));

    // ✅ FIX 1: Set proper Communication Profile
    try {
      await _engine!
          .setChannelProfile(ChannelProfileType.channelProfileCommunication);
      await _engine!.setAudioProfile(
        profile: AudioProfileType.audioProfileSpeechStandard,
        scenario: AudioScenarioType.audioScenarioDefault,
      );
      print('[AgoraService] ✅ Audio profile set to communication');
    } catch (e) {
      print('[AgoraService] ⚠️ Audio profile error: $e');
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

    // Enable audio for all calls
    print('[AgoraService] 🎵 enableAudio() called');
    await _engine!.enableAudio();

    if (isVideo) {
      print('[AgoraService] 🎥 enableVideo() called');
      await _engine!.enableVideo();
      await _engine!.startPreview();
      await _engine!.muteLocalVideoStream(false);
    } else {
      print('[AgoraService] 🎵 disableVideo() called (audio-only call)');
      await _engine!.disableVideo();
    }

    // Configure channel options
    final channelOptions = ChannelMediaOptions(
      autoSubscribeAudio: true,
      autoSubscribeVideo: isVideo,
      publishMicrophoneTrack: true,
      publishCameraTrack: isVideo,
      clientRoleType: ClientRoleType.clientRoleBroadcaster,
    );

    print(
        '[AgoraService] 🎵 About to call joinChannel with token, channelId=$channelName');
    await _engine!.joinChannel(
      token: token,
      channelId: channelName,
      uid: uid,
      options: channelOptions,
    );

    print('[AgoraService] 🎵 joinChannel completed');
    
    // ✅ MINIMAL FIX: Only enable local audio once (let Agora handle everything else)
    // DO NOT: setAudioProfile, adjustVolumes, setDefaultAudioRoute, etc.
    // These cause Android AudioPolicy to mute the output
    try {
      await _engine!.enableLocalAudio(true);
      print('[AgoraService] ✅ Local audio enabled - AUDIO SHOULD WORK NOW');
    } catch (e) {
      print('[AgoraService] ❌ enableLocalAudio error: $e');
    }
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
