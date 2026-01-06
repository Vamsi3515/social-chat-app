
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'api_service.dart';
import '../models/call_history.dart';


class CallApi {
  // Requests an Agora token from backend for a given channel and uid.
  // Backend should implement `ApiConfig.agoraTokenEndpoint` to return JSON: {"token": "...", "appId": "..."}
  static Future<Map<String, dynamic>?> fetchAgoraToken(String channel, int uid) async {
    final uri = Uri.parse('${ApiConfig.agoraTokenEndpoint}?channel=$channel&uid=$uid');
    try {
      final token = await ApiService.getToken();
      final headers = <String, String>{};
      if (token != null) headers['Authorization'] = 'Bearer $token';

      final res = await http.get(uri, headers: headers);
      if (res.statusCode == 200) {
        return json.decode(res.body) as Map<String, dynamic>;
      }
      print('[CallApi] fetchAgoraToken failed: ${res.statusCode} ${res.body}');
    } catch (e) {
      print('[CallApi] fetchAgoraToken exception: $e');
    }
    return null;
  }

  // Log a call (initiated, rejected, ended, etc)
  static Future<Map<String, dynamic>?> logCall(Map<String, dynamic> payload) async {
    final uri = Uri.parse(ApiConfig.callLogEndpoint);
    try {
      final token = await ApiService.getToken();
      final headers = {'Content-Type': 'application/json'};
      if (token != null) headers['Authorization'] = 'Bearer $token';

      print('[CallApi] 📝 Logging call with payload: $payload');
      
      final res = await http.post(uri, body: json.encode(payload), headers: headers);
      
      if (res.statusCode == 200 || res.statusCode == 201) {
        final responseBody = json.decode(res.body) as Map<String, dynamic>;
        print('[CallApi] ✅ logCall success: id=${responseBody['id']} status=${res.statusCode} response=$responseBody');
        return responseBody;
      }
      
      print('[CallApi] ❌ logCall failed: ${res.statusCode} ${res.body}');
      return null;
    } catch (e) {
      print('[CallApi] ❌ logCall exception: $e');
      return null;
    }
  }

  // Fetch call history for the authenticated user
  static Future<List<CallHistory>> fetchCallHistory() async {
    final uri = Uri.parse('${ApiConfig.callLogEndpoint}/history');
    try {
      final token = await ApiService.getToken();
      final headers = <String, String>{};
      if (token != null) headers['Authorization'] = 'Bearer $token';

      print('[CallApi] fetchCallHistory: token=${token?.substring(0, 20)}..., headers=$headers, url=$uri');

      final res = await http.get(uri, headers: headers);
      print('[CallApi] fetchCallHistory: response status=${res.statusCode}, body=${res.body}');
      if (res.statusCode == 200) {
        final List<dynamic> data = json.decode(res.body);
        return data.map((e) => CallHistory.fromJson(e as Map<String, dynamic>)).toList();
      }
      print('[CallApi] fetchCallHistory failed: ${res.statusCode} ${res.body}');
    } catch (e) {
      print('[CallApi] fetchCallHistory exception: $e');
    }
    return [];
  }

  // Update call status (rejected, ended, etc)
  static Future<bool> updateCallStatus(int callId, String status, {int duration = 0}) async {
    final uri = Uri.parse('${ApiConfig.callLogEndpoint}/$callId/status');
    try {
      final token = await ApiService.getToken();
      final headers = {'Content-Type': 'application/json'};
      if (token != null) headers['Authorization'] = 'Bearer $token';

      final payload = {
        'status': status,
        'duration': duration,
      };

      final res = await http.put(uri, body: json.encode(payload), headers: headers);
      if (res.statusCode == 200) return true;
      print('[CallApi] updateCallStatus failed: ${res.statusCode} ${res.body}');
      return false;
    } catch (e) {
      print('[CallApi] updateCallStatus exception: $e');
      return false;
    }
  }

  // Delete a call from user's history (soft delete - only for current user)
  static Future<bool> deleteCall(int callId) async {
    final uri = Uri.parse('${ApiConfig.callLogEndpoint}/$callId');
    try {
      final token = await ApiService.getToken();
      final headers = <String, String>{};
      if (token != null) headers['Authorization'] = 'Bearer $token';

      final res = await http.delete(uri, headers: headers);
      if (res.statusCode == 200) return true;
      print('[CallApi] deleteCall failed: ${res.statusCode} ${res.body}');
      return false;
    } catch (e) {
      print('[CallApi] deleteCall exception: $e');
      return false;
    }
  }
}