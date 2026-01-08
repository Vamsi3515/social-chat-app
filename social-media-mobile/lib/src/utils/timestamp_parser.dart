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
}
