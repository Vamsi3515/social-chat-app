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

    // ✅ FIX 2: Enable Speakerphone immediately (MUST be true, not false!)
    try {
      await _engine!.setEnableSpeakerphone(true);
      print('[AgoraService] ✅ Speakerphone ENABLED');
    } catch (e) {
      print('[AgoraService] ⚠️ setEnableSpeakerphone error: $e');
    }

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

    // 🔊 FORCE AUDIO ENABLE + UNMUTE (MANDATORY - THIS IS THE FIX!)
    print('[AgoraService] 🔊 FORCE UNMUTING AUDIO - EXPLICITLY');
    try {
      // Re-enable audio (in case it was disabled anywhere)
      await _engine!.enableAudio();
      print('[AgoraService] ✅ Audio re-enabled');

      // Force speakerphone
      await _engine!.setEnableSpeakerphone(true);
      print('[AgoraService] ✅ Speakerphone forced ON');

      // UNMUTE MICROPHONE (this is critical!)
      await _engine!.muteLocalAudioStream(false);
      print('[AgoraService] ✅ Microphone UNMUTED');

      // UNMUTE REMOTE AUDIO (this is critical!)
      await _engine!.muteAllRemoteAudioStreams(false);
      print('[AgoraService] ✅ Remote audio UNMUTED');

      // Set proper audio profile for communication
      await _engine!.setAudioProfile(
        profile: AudioProfileType.audioProfileSpeechStandard,
        scenario: AudioScenarioType.audioScenarioDefault,
      );
      print('[AgoraService] ✅ Audio profile set to SPEECH (not music/game)');

      print('[AgoraService] 🔊🔊🔊 AUDIO EXPLICITLY UNMUTED - SHOULD HEAR AUDIO NOW 🔊🔊🔊');
    } catch (e) {
      print('[AgoraService] ❌ Audio unmute error: $e');
      print('[AgoraService] ⚠️ Stack trace: ${StackTrace.current}');
    }

    print(
        '[AgoraService] 🎵 Setting audio route to SPEAKERPHONE (not earpiece)');
    try {
      // ✅ FIX 3: MUST BE TRUE (speaker) not false (earpiece which is silent!)
      await _engine!.setDefaultAudioRouteToSpeakerphone(true);
      print(
          '[AgoraService] ✅ Audio route FORCED to Speakerphone - AUDIO WILL BE AUDIBLE');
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
