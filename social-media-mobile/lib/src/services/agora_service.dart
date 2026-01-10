import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';

/// Minimal Agora wrapper aligned with the official Flutter audio quickstart.
class AgoraService {
  AgoraService(this.appId);

  final String appId;
  RtcEngine? _engine;
  RtcEngine? get engine => _engine;
  
  /// Store the last known remote user ID so new screens can retrieve it
  int _lastRemoteUid = 0;
  int get lastRemoteUid => _lastRemoteUid;

  final StreamController<int> _remoteUidController =
      StreamController.broadcast();
  Stream<int> get onRemoteUid => _remoteUidController.stream;

  final StreamController<bool> _remoteVideoMutedController =
      StreamController.broadcast();
  Stream<bool> get onRemoteVideoMuted => _remoteVideoMutedController.stream;

  // NEW: Stream to notify when remote user leaves the call
  final StreamController<int> _remoteUserLeftController =
      StreamController.broadcast();
  Stream<int> get onRemoteUserLeft => _remoteUserLeftController.stream;

  Future<void> initialize() async {
    if (_engine != null) return;

    _engine = createAgoraRtcEngine();
    await _engine!.initialize(RtcEngineContext(appId: appId));

    await _engine!.setChannelProfile(
      ChannelProfileType.channelProfileCommunication,
    );
    await _engine!.setAudioProfile(
      profile: AudioProfileType.audioProfileSpeechStandard,
      scenario: AudioScenarioType.audioScenarioDefault,
    );

    _engine!.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          print('[AgoraService] onJoinChannelSuccess channel=${connection.channelId} uid=${connection.localUid}');
        },
        onUserJoined: (connection, remoteUid, elapsed) {
          print('[AgoraService] onUserJoined uid=$remoteUid');
          _lastRemoteUid = remoteUid;  // Store for later retrieval
          _remoteUidController.add(remoteUid);
        },
        onUserOffline: (connection, remoteUid, reason) {
          print('[AgoraService] onUserOffline uid=$remoteUid reason=$reason');
          _lastRemoteUid = 0;  // Clear stored UID
          _remoteUidController.add(0);
          
          // CRITICAL: Notify that remote user has left - this is a backup for CALL_END
          // If the WebSocket signal doesn't arrive, this will still end the call
          if (reason == UserOfflineReasonType.userOfflineQuit || 
              reason == UserOfflineReasonType.userOfflineDropped) {
            print('[AgoraService] 🔴 Remote user LEFT the call - emitting onRemoteUserLeft');
            _remoteUserLeftController.add(remoteUid);
          }
        },
        onRemoteVideoStateChanged: (
          connection,
          remoteUid,
          RemoteVideoState state,
          RemoteVideoStateReason reason,
          int elapsed,
        ) {
          final muted = state == RemoteVideoState.remoteVideoStateStopped ||
              reason == RemoteVideoStateReason.remoteVideoStateReasonLocalMuted ||
              reason == RemoteVideoStateReason.remoteVideoStateReasonRemoteMuted;
          print('[AgoraService] onRemoteVideoStateChanged uid=$remoteUid state=$state reason=$reason muted=$muted');
          _remoteVideoMutedController.add(muted);
        },
        onError: (err, msg) {
          print('[AgoraService] onError code=$err msg=$msg');
        },
      ),
    );
  }

  Future<void> joinChannel({
    required String token,
    required String channelName,
    required int uid,
    bool isVideo = false,
  }) async {
    if (_engine == null) await initialize();

    print('[AgoraService] joinChannel channel=$channelName uid=$uid isVideo=$isVideo');

    await _engine!.enableAudio();
    if (isVideo) {
      await _engine!.enableVideo();
      await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      await _engine!.setVideoEncoderConfiguration(
        const VideoEncoderConfiguration(
          dimensions: VideoDimensions(width: 640, height: 360),
          frameRate: 15,
          bitrate: 0,
        ),
      );
      await _engine!.startPreview();
    } else {
      await _engine!.disableVideo();
    }

    await _engine!.joinChannel(
      token: token,
      channelId: channelName,
      uid: uid,
      options: ChannelMediaOptions(
        autoSubscribeAudio: true,
        autoSubscribeVideo: isVideo,
        publishCameraTrack: isVideo,
        publishMicrophoneTrack: true,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
      ),
    );
  }

  Future<void> leaveChannel() async {
    if (_engine == null) return;
    await _engine!.leaveChannel();
  }

  Future<void> dispose() async {
    await leaveChannel();
    await _remoteUidController.close();
    await _remoteVideoMutedController.close();
    await _remoteUserLeftController.close();
    if (_engine != null) {
      await _engine!.release();
      _engine = null;
    }
  }

  // Convenience helpers
  Future<void> muteLocalAudio(bool mute) async {
    if (_engine != null) {
      await _engine!.muteLocalAudioStream(mute);
    }
  }

  Future<void> switchCamera() async {
    if (_engine != null) {
      await _engine!.switchCamera();
    }
  }
}
