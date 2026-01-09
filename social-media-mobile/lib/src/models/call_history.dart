import 'package:flutter/foundation.dart';
import '../utils/timestamp_parser.dart';

enum CallType { audio, video }
enum CallStatus { initiated, accepted, declined, ended }

class CallHistory {
  final int id;
  final int initiatorId;  // Person who started the call
  final int receiverId;   // Person receiving the call
  final CallType type;    // AUDIO or VIDEO
  final CallStatus status; // INITIATED, ACCEPTED, DECLINED, ENDED
  final int duration;     // seconds
  final DateTime createdAt;

  CallHistory({
    required this.id,
    required this.initiatorId,
    required this.receiverId,
    required this.type,
    required this.status,
    required this.duration,
    required this.createdAt,
  });

  factory CallHistory.fromJson(Map<String, dynamic> json) {
    // Parse call type (backend returns "AUDIO" or "VIDEO" as strings)
    String? callTypeStr = json['callType'] as String? ?? json['type'] as String?;
    CallType callTypeEnum = CallType.audio;
    if (callTypeStr != null && callTypeStr.toUpperCase() == 'VIDEO') {
      callTypeEnum = CallType.video;
    }

    // Parse call status - accept either String or CallStatus enum
    dynamic statusValue = json['status'];
    print('[CallHistory.fromJson] 🔍 Raw status value: "$statusValue" (type: ${statusValue.runtimeType})');
    CallStatus statusEnum = _parseCallStatus(statusValue ?? 'INITIATED');

    // Parse ID
    final idValue = json['id'];
    final id = idValue is int ? idValue : (idValue == null ? -1 : int.tryParse(idValue.toString()) ?? -1);
    
    if (id <= 0) {
      print('[CallHistory] ⚠️ WARNING: Invalid ID found in response: $json');
    }

    return CallHistory(
      id: id,
      initiatorId: json['initiatorId'] as int? ?? 0,
      receiverId: json['receiverId'] as int? ?? 0,
      type: callTypeEnum,
      status: statusEnum,
      duration: json['duration'] is int ? json['duration'] as int : (json['duration'] == null ? 0 : int.tryParse(json['duration'].toString()) ?? 0),
      createdAt: TimestampParser.parseDynamic(json['createdAt']),
    );
  }

  static CallStatus _parseCallStatus(dynamic statusInput) {
    // Handle null case
    if (statusInput == null) {
      print('[CallHistory] ⚠️ statusInput is null, defaulting to INITIATED');
      return CallStatus.initiated;
    }
    
    // Handle if already a CallStatus enum
    if (statusInput is CallStatus) {
      print('[CallHistory] ✅ statusInput is already CallStatus: $statusInput');
      return statusInput;
    }
    
    // Convert to string and uppercase
    String statusStr = statusInput.toString().toUpperCase();
    print('[CallHistory] 🔍 Parsing status from: "$statusInput" → "$statusStr"');
    
    switch (statusStr) {
      case 'ACCEPTED':
        return CallStatus.accepted;
      case 'DECLINED':
        return CallStatus.declined;
      case 'ENDED':
        return CallStatus.ended;
      case 'INITIATED':
      default:
        print('[CallHistory] ⚠️ Unknown status "$statusStr", defaulting to INITIATED');
        return CallStatus.initiated;
    }
  }

  /// Check if this call was missed by the given user
  bool isMissedBy(int userId) {
    // A call is missed if:
    // 1. The user is the receiver AND
    // 2. Status is NOT 'accepted' AND 'ended' (i.e., was declined, not answered, or still initiated)
    if (userId != receiverId) return false; // Only receivers can miss calls
    
    // Missed if: declined OR still initiated (not picked up)
    return status == CallStatus.declined || status == CallStatus.initiated;
  }}