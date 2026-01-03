import 'package:flutter/material.dart';
import '../../services/call_signaling_service.dart';
import '../../state/call_state_manager.dart';
import '../../screens/call_screen.dart';
import '../../services/api_service.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

class IncomingCallScreen extends StatefulWidget {
  final Map<String, dynamic> payload;

  const IncomingCallScreen({super.key, required this.payload});

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  int _myUserId = 0;

  @override
  void initState() {
    super.initState();
    // play ringtone
    FlutterRingtonePlayer().playRingtone(looping: true, volume: 1.0);
    ApiService.getUserId().then((id) {
      setState(() => _myUserId = id ?? 0);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    FlutterRingtonePlayer().stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final payload = widget.payload;
    final fromUserId = payload['fromUserId'] as int? ?? 0;
    final channel = payload['channelName'] as String? ?? '';
    final isVideo = payload['isVideo'] as bool? ?? true;

    return Scaffold(
      backgroundColor: Colors.black87,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.call, size: 72, color: Colors.white),
              const SizedBox(height: 12),
              Text('Incoming ${isVideo ? 'Video' : 'Audio'} Call',
                  style: const TextStyle(color: Colors.white, fontSize: 22)),
              const SizedBox(height: 8),
              Text('From user $fromUserId',
                  style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.green),
                    onPressed: () async {
                      print(
                          '\n\n===== [IncomingCallScreen] ACCEPT BUTTON PRESSED =====');
                      print('[IncomingCallScreen] 🟢 onPressed callback FIRED');
                      FlutterRingtonePlayer().stop();
                      final myId = _myUserId != 0
                          ? _myUserId
                          : await ApiService.getUserId();
                      print(
                          '[IncomingCallScreen] 🟢 myId=$myId fromUserId=$fromUserId channel=$channel');
                      // Send accept signal to backend
                      print(
                          '[IncomingCallScreen] ✅ Calling sendCallAccept with isVideo=$isVideo');
                      CallSignalingService().sendCallAccept(
                          fromUserId: myId ?? 0,
                          toUserId: fromUserId,
                          channelName: channel,
                          isVideo: isVideo);
                      print('[IncomingCallScreen] ✅ sendCallAccept completed');
                      // Update global state only. UI will react to CallStateManager changes.
                      try {
                        print(
                            '[IncomingCallScreen] ✅ Calling setInCall with payload=$payload');
                        CallStateManager().setInCall(widget.payload);
                        print('[IncomingCallScreen] ✅ setInCall completed');
                      } catch (e) {
                        print('[IncomingCallScreen] ❌ setInCall error: $e');
                      }
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Accept'),
                  ),
                  const SizedBox(width: 20),
                  ElevatedButton.icon(
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.red),
                    onPressed: () async {
                      FlutterRingtonePlayer().stop();
                      final myId = _myUserId != 0
                          ? _myUserId
                          : await ApiService.getUserId();
                      CallSignalingService().sendCallReject(
                          fromUserId: myId ?? 0,
                          toUserId: fromUserId,
                          channelName: channel);
                      try {
                        CallStateManager().endCall();
                      } catch (_) {}
                    },
                    icon: const Icon(Icons.close),
                    label: const Text('Reject'),
                  ),
                ],
              )
            ],
          ),
        ),
      ),
    );
  }
}
