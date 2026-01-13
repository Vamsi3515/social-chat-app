import 'package:flutter/material.dart';
import '../models/message.dart';

/// MessageStatusIndicator - Shows message read status as ticks
/// 
/// ✓  = SENT (message delivered to server)
/// ✓✓ = READ (message read by recipient)
/// ⏱  = SENDING (message being sent)
class MessageStatusIndicator extends StatelessWidget {
  final Message message;
  final Color? color;

  const MessageStatusIndicator({
    Key? key,
    required this.message,
    this.color,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final finalColor = color ?? Colors.grey[600];

    // Return appropriate icon based on message status
    switch (message.status) {
      case MessageStatus.sending:
        // ⏱ Single dot for "sending"
        return Padding(
          padding: const EdgeInsets.only(left: 4.0),
          child: Text(
            '⏱',
            style: TextStyle(fontSize: 10, color: finalColor),
          ),
        );

      case MessageStatus.sent:
        // ✓ Single tick for "sent"
        return Padding(
          padding: const EdgeInsets.only(left: 4.0),
          child: Text(
            '✓',
            style: TextStyle(fontSize: 11, color: finalColor, fontWeight: FontWeight.bold),
          ),
        );

      case MessageStatus.read:
        // ✓✓ Double ticks for "read"
        return Padding(
          padding: const EdgeInsets.only(left: 4.0),
          child: Text(
            '✓✓',
            style: TextStyle(
              fontSize: 11,
              color: Colors.blue, // Blue for read (like WhatsApp)
              fontWeight: FontWeight.bold,
            ),
          ),
        );
    }
  }
}

/// MessageStatusText - Returns text description of message status
String getMessageStatusText(MessageStatus status) {
  switch (status) {
    case MessageStatus.sending:
      return 'Sending...';
    case MessageStatus.sent:
      return 'Sent';
    case MessageStatus.read:
      return 'Read';
  }
}

/// MessageStatusIcon - Returns a more descriptive icon
Widget getMessageStatusIcon(MessageStatus status, {Color? color}) {
  final finalColor = color ?? Colors.grey[600];

  switch (status) {
    case MessageStatus.sending:
      return SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(
          strokeWidth: 1,
          valueColor: AlwaysStoppedAnimation<Color>(finalColor ?? Colors.grey),
        ),
      );

    case MessageStatus.sent:
      return Icon(Icons.check, size: 14, color: finalColor);

    case MessageStatus.read:
      return Icon(Icons.done_all, size: 14, color: Colors.blue);
  }
}
