import 'package:flutter/material.dart';

class CallScreen extends StatelessWidget {
  final int userId;
  final bool video;
  const CallScreen({super.key, required this.userId, required this.video});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(video ? 'Video Call' : 'Audio Call')),
      body: Center(
        child: Text('Calling user $userId... (${video ? 'Video' : 'Audio'})'),
      ),
    );
  }
}
