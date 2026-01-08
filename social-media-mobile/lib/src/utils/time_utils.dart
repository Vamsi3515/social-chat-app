import 'package:flutter/material.dart';

/// A widget that displays dynamic "time ago" text that updates automatically
class TimeAgoWidget extends StatefulWidget {
  final DateTime timestamp;
  final TextStyle? style;

  const TimeAgoWidget({
    super.key,
    required this.timestamp,
    this.style,
  });

  @override
  State<TimeAgoWidget> createState() => _TimeAgoWidgetState();
}

class _TimeAgoWidgetState extends State<TimeAgoWidget> {
  late String _timeAgoText;
  late Duration _updateInterval;

  @override
  void initState() {
    super.initState();
    _updateTimeAgo();
    _scheduleNextUpdate();
  }

  void _updateTimeAgo() {
    final diff = DateTime.now().difference(widget.timestamp);
    
    // Determine update interval based on time elapsed
    if (diff.inSeconds < 60) {
      _timeAgoText = formatTimeAgo(diff);
      _updateInterval = const Duration(seconds: 5); // Update every 5 seconds for recent posts
    } else if (diff.inMinutes < 60) {
      _timeAgoText = formatTimeAgo(diff);
      _updateInterval = const Duration(minutes: 1); // Update every minute
    } else if (diff.inHours < 24) {
      _timeAgoText = formatTimeAgo(diff);
      _updateInterval = const Duration(hours: 1); // Update every hour
    } else {
      _timeAgoText = formatTimeAgo(diff);
      _updateInterval = const Duration(days: 1); // Update daily for older posts
    }
  }

  void _scheduleNextUpdate() {
    Future.delayed(_updateInterval, () {
      if (mounted) {
        setState(() {
          _updateTimeAgo();
        });
        _scheduleNextUpdate();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Text(_timeAgoText, style: widget.style);
  }
}

/// Format time difference as human-readable string
String formatTimeAgo(Duration diff) {
  if (diff.inSeconds < 5) return 'just now';
  if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
  return '${(diff.inDays / 365).floor()}y ago';
}

/// Get time ago string from DateTime
String getTimeAgo(DateTime timestamp) {
  final diff = DateTime.now().difference(timestamp);
  return formatTimeAgo(diff);
}
