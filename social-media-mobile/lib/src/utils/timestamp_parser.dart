import 'package:flutter/material.dart';

/// Utility class for parsing timestamps from backend that are in UTC
class TimestampParser {
  /// Parse timestamp from backend as UTC
  /// Backend sends LocalDateTime without timezone indicator, which is in UTC
  static DateTime parseUtc(String? timestamp) {
    if (timestamp == null || timestamp.isEmpty) {
      return DateTime.now().toUtc();
    }

    try {
      // If timestamp already has 'Z' or timezone info, parse normally
      if (timestamp.endsWith('Z') || 
          timestamp.contains('+') || 
          (timestamp.contains('T') && timestamp.split('T').last.contains('-'))) {
        return DateTime.parse(timestamp).toUtc();
      }
      
      // Otherwise, add 'Z' to indicate it's UTC time
      return DateTime.parse(timestamp + 'Z');
    } catch (e) {
      debugPrint('Error parsing timestamp: $timestamp, error: $e');
      return DateTime.now().toUtc();
    }
  }

  /// Parse timestamp that might be dynamic (from JSON)
  static DateTime parseDynamic(dynamic timestamp) {
    if (timestamp == null) {
      return DateTime.now().toUtc();
    }
    
    if (timestamp is DateTime) {
      return timestamp.toUtc();
    }
    
    return parseUtc(timestamp.toString());
  }

  /// Format timestamp as relative time (e.g., "just now", "5 min ago", "2 hrs ago")
  /// Supports: 0-60 sec, minutes, hours, days
  static String formatRelativeTime(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    // Less than 60 seconds
    if (difference.inSeconds < 60) {
      return 'just now';
    }
    
    // Minutes (1 - 59)
    if (difference.inMinutes < 60) {
      final mins = difference.inMinutes;
      return '$mins min${mins > 1 ? 's' : ''}';
    }
    
    // Hours (1 - 23)
    if (difference.inHours < 24) {
      final hrs = difference.inHours;
      return '$hrs hr${hrs > 1 ? 's' : ''}';
    }
    
    // Days
    final days = difference.inDays;
    return '$days day${days > 1 ? 's' : ''}';
  }

  /// Format timestamp as relative time ago (e.g., "just now", "5 min ago", "2 hrs ago")
  static String formatRelativeTimeAgo(DateTime timestamp) {
    final relative = formatRelativeTime(timestamp);
    if (relative == 'just now') {
      return 'just now';
    }
    return '$relative ago';
  }

  /// Format for display in chat - shows local time converted from UTC
  static String formatForChat(String? timestamp) {
    if (timestamp == null || timestamp.isEmpty) {
      return 'just now';
    }
    
    try {
      final dateTime = parseUtc(timestamp);
      final local = dateTime.toLocal();
      return formatRelativeTime(local);
    } catch (e) {
      debugPrint('Error formatting timestamp for chat: $e');
      return 'just now';
    }
  }
}
