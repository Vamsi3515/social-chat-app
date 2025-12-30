import 'package:flutter/material.dart';

class CallingLoaderScreen extends StatelessWidget {
  final Map<String, dynamic> payload;
  const CallingLoaderScreen({super.key, required this.payload});

  @override
  Widget build(BuildContext context) {
    final channel = payload['channelName'] as String? ?? '';
    final isVideo = payload['isVideo'] as bool? ?? true;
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
            ],
          ),
        ),
      ),
    );
  }
}
