import 'package:flutter/foundation.dart';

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
    return CallHistory(
      id: json['id'] as int? ?? 0,
      initiatorId: json['initiatorId'] as int? ?? 0,
      callerId: json['callerId'] as int? ?? 0,
      calleeId: json['calleeId'] as int? ?? 0,
      type: (json['type'] as String).toLowerCase() == 'video' ? CallType.video : CallType.audio,
      status: json['status'] as String? ?? '',
      channel: json['channel'] as String? ?? '',
      duration: json['duration'] as int? ?? 0,
      recordingUrl: json['recordingUrl'] as String?,
      createdAt: json['createdAt'] != null ? DateTime.parse(json['createdAt']) : DateTime.now(),
    );
  }
}
