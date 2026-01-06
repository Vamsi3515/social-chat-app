import 'package:flutter/material.dart';
import '../../state/call_state_manager.dart';
import '../../services/call_signaling_service.dart';
import '../../services/api_service.dart';
import '../../services/call_api.dart';
import '../../services/chat_websocket_service.dart';
import '../../models/call_history.dart';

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
                  print('[CallingLoaderScreen] ❌ End button pressed - cancelling call');
                  
                  try {
                    // Send CALL_REJECT to notify receiver
                    CallSignalingService().sendCallReject(
                      fromUserId: fromUserId,
                      toUserId: toUserId,
                      channelName: channel,
                    );
                  } catch (e) {
                    print('[CallingLoaderScreen] ⚠️ Failed to send reject signal: $e');
                  }
                  
                  try {
                    // Update the call record in the database with "rejected" status
                    print('[CallingLoaderScreen] 📝 Fetching calls to find call ID for channel: $channel');
                    final calls = await CallApi.fetchCallHistory();
                    
                    // Find the call matching this channel (should be the most recent one with this channel)
                    CallHistory? targetCall;
                    for (final call in calls) {
                      if (call.channel == channel && call.status.toLowerCase() == 'initiated') {
                        targetCall = call;
                        break;
                      }
                    }
                    
                    if (targetCall != null) {
                      print('[CallingLoaderScreen] ✅ Found call ID: ${targetCall.id} for channel: $channel');
                      final success = await CallApi.updateCallStatus(targetCall.id, 'rejected', duration: 0);
                      if (success) {
                        print('[CallingLoaderScreen] ✅ Call status updated to rejected');
                        
                        // Notify all listeners that call history changed - use WebSocket to notify CallsScreenV2
                        print('[CallingLoaderScreen] 📡 Broadcasting CALL_HISTORY_UPDATED notification');
                        try {
                          ChatWebSocketService().sendCallSignal('CALL_HISTORY_UPDATED', {
                            'type': 'CALL_STATUS_CHANGED',
                            'callId': targetCall.id,
                            'status': 'rejected',
                          });
                        } catch (e) {
                          print('[CallingLoaderScreen] ⚠️ Failed to broadcast: $e');
                        }
                      } else {
                        print('[CallingLoaderScreen] ❌ Failed to update call status');
                      }
                    } else {
                      print('[CallingLoaderScreen] ⚠️ Call not found in history for channel: $channel');
                    }
                  } catch (e) {
                    print('[CallingLoaderScreen] ⚠️ Error updating call status: $e');
                  }
                  
                  try {
                    // Reset call state to IDLE
                    CallStateManager().reset();
                  } catch (e) {
                    print('[CallingLoaderScreen] ⚠️ Failed to reset call state: $e');
                  }
                  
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
