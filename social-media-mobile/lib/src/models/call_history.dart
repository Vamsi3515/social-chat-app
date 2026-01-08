import 'package:flutter/foundation.dart';
import '../utils/timestamp_parser.dart';

enum CallType { audio, video }

class CallHistory {
  final int id;
  final int initiatorId;
  final int callerId;
  final int calleeId;
  final CallType type;
  final String status;
  final String channel;
  final int duration;
  final String? recordingUrl;
  final DateTime createdAt;

  CallHistory({
    required this.id,
    required this.initiatorId,
    required this.callerId,
    required this.calleeId,
    required this.type,
    required this.status,
    required this.channel,
    required this.duration,
    this.recordingUrl,
    required this.createdAt,
  });

  factory CallHistory.fromJson(Map<String, dynamic> json) {
    String? typeStr = json['type'] as String?;
    CallType typeEnum;
    if (typeStr == null) {
      typeEnum = CallType.audio; // default if missing
    } else if (typeStr.toLowerCase() == 'video') {
      typeEnum = CallType.video;
    } else {
      typeEnum = CallType.audio;
    }

    // Parse ID - CRITICAL for multi-select deletion
    final idValue = json['id'];
    final id = idValue is int ? idValue : (idValue == null ? -1 : int.tryParse(idValue.toString()) ?? -1);
    
    if (id <= 0) {
      print('[CallHistory] ⚠️ WARNING: Invalid ID found in response: $json');
    }

    return CallHistory(
      id: id,
      initiatorId: json['initiatorId'] as int? ?? 0,
      callerId: json['callerId'] as int? ?? 0,
      calleeId: json['calleeId'] is int ? json['calleeId'] as int : (json['calleeId'] == null ? 0 : int.tryParse(json['calleeId'].toString()) ?? 0),
      type: typeEnum,
      status: json['status'] as String? ?? '',
      channel: json['channel'] as String? ?? '',
      duration: json['duration'] is int ? json['duration'] as int : (json['duration'] == null ? 0 : int.tryParse(json['duration'].toString()) ?? 0),
      recordingUrl: json['recordingUrl'] as String?,
      createdAt: TimestampParser.parseDynamic(json['createdAt']),
    );
  }
}
