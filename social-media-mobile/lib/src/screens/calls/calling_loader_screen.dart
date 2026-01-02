import 'package:flutter/material.dart';
import '../../state/call_state_manager.dart';
import '../../services/call_signaling_service.dart';
import '../../services/api_service.dart';

class CallingLoaderScreen extends StatelessWidget {
  final Map<String, dynamic> payload;
  const CallingLoaderScreen({super.key, required this.payload});

  @override
  Widget build(BuildContext context) {
    final channel = payload['channelName'] as String? ?? '';
    final isVideo = payload['isVideo'] as bool? ?? true;
    final fromUserId = payload['fromUserId'] as int? ?? 0;
    final toUserId = payload['toUserId'] as int? ?? 0;

    return Scaffold(
      backgroundColor: Colors.black87,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(isVideo ? 'Calling (video)...' : 'Calling (audio)...', style: const TextStyle(color: Colors.white, fontSize: 18)),
              const SizedBox(height: 8),
              Text(channel, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () async {
                  print('[CallingLoaderScreen] End button pressed - cancelling call');
                  try {
                    // Send CALL_REJECT to notify receiver
                    CallSignalingService().sendCallReject(
                      fromUserId: fromUserId,
                      toUserId: toUserId,
                      channelName: channel,
                    );
                  } catch (_) {}
                  
                  try {
                    // Reset call state to IDLE
                    CallStateManager().reset();
                  } catch (_) {}
                  
                  // Pop back to previous screen
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                icon: const Icon(Icons.call_end),
                label: const Text('End Call'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
