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
    // Wait to ensure channel join callback has fired and audio track is initialized
    await Future.delayed(Duration(milliseconds: 200));

    // ✅ FIX 3: MINIMAL AUDIO ROUTING (DO NOT use setEnableSpeakerphone - it causes -3 errors)
    print('[AgoraService] 🔊 Initializing audio (minimal correct approach)');
    try {
      // 1. Enable audio subsystem
      await _engine!.enableAudio();

      // 2. Communication mode (MANDATORY - already set in initialize, but ensure here)
      await _engine!.setAudioProfile(
        profile: AudioProfileType.audioProfileSpeechStandard,
        scenario: AudioScenarioType.audioScenarioDefault,
      );

      // 3. DO NOT touch setEnableSpeakerphone - Agora manages routing internally
      // This causes -3 errors and destabilizes audio
      await _engine!.setDefaultAudioRouteToSpeakerphone(true);

      // 4. Explicit unmute (once)
      await _engine!.muteLocalAudioStream(false);
      await _engine!.muteAllRemoteAudioStreams(false);

      print('[AgoraService] ✅ Audio initialized correctly');
    } catch (e) {
      print('[AgoraService] ❌ Audio init error: $e');
    }

    // 🔥 CRITICAL: LOCK AUDIO FOCUS FOR CALLS (ROOT CAUSE FIX!)
    // Android mutes mic if app does NOT own audio focus
    print('[AgoraService] 🔥 LOCKING AUDIO FOCUS for communication');
    try {
      // Request audio focus and lock it for this app
      await _engine!.setAudioFocusParameters(
        true,  // request focus
        true,  // remove focus on leave
      );
      print('[AgoraService] ✅ Audio focus requested and locked');

      // Explicitly enable local audio (different from mute)
      await _engine!.enableLocalAudio(true);
      print('[AgoraService] ✅ Local audio explicitly enabled');

      // Force communication mode AGAIN after focus is locked
      await _engine!.setAudioProfile(
        profile: AudioProfileType.audioProfileSpeechStandard,
        scenario: AudioScenarioType.audioScenarioCommunication,
      );
      print('[AgoraService] ✅ Audio profile set to COMMUNICATION mode');

      // Set volumes explicitly (Android default may be 0)
      await _engine!.adjustRecordingSignalVolume(100);
      print('[AgoraService] ✅ Recording signal volume set to 100');
      
      await _engine!.adjustPlaybackSignalVolume(100);
      print('[AgoraService] ✅ Playback signal volume set to 100');

      // Route to speaker AFTER focus is locked
      await Future.delayed(const Duration(milliseconds: 300));
      await _engine!.setDefaultAudioRouteToSpeakerphone(true);
      print('[AgoraService] ✅ Audio route forced to SPEAKER');

      print('[AgoraService] 🔊🔊🔊 AUDIO FOCUS LOCKED + VOLUMES FORCED - AUDIO SHOULD WORK NOW 🔊🔊🔊');
    } catch (e) {
      print('[AgoraService] ❌ Audio focus error: $e');
      print('[AgoraService] ⚠️ Stack trace: ${StackTrace.current}');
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
