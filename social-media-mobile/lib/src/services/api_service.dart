import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/post.dart';

class ApiService {
  // Use your computer's IP address instead of localhost for physical device testing
  static const String baseUrl = 'http://192.168.31.74:8080/api';
  static const String _tokenKey = 'accessToken';
  static const String _userIdKey = 'userId';
  static const String _usernameKey = 'username';
  static const String _emailKey = 'email';
  static const String _fullNameKey = 'fullName';

  static String _extractErrorMessage(http.Response response, String fallback) {
    try {
      if (response.body.isNotEmpty) {
        final decoded = json.decode(response.body);
        if (decoded is Map<String, dynamic>) {
          if (decoded['message'] is String && (decoded['message'] as String).isNotEmpty) {
            return decoded['message'] as String;
          }
          if (decoded['error'] is String && (decoded['error'] as String).isNotEmpty) {
            return decoded['error'] as String;
          }
          if (decoded['errors'] is List && (decoded['errors'] as List).isNotEmpty) {
            final first = (decoded['errors'] as List).first;
            if (first is String && first.isNotEmpty) return first;
          }
        }
        if (decoded is String && decoded.isNotEmpty) return decoded;
      }
    } catch (_) {
      // Ignore parse issues, fall back to provided message.
    }
    return fallback;
  }

  // Public wrapper for error extraction so other services can reuse it
  static String extractErrorMessage(http.Response response, String fallback) {
    return _extractErrorMessage(response, fallback);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token != null) {
      print('[TOKEN RETRIEVED] ${token.substring(0, min(20, token.length))}...');
    } else {
      print('[TOKEN RETRIEVED] null');
    }
    return token;
  }

  static Future<void> setToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  static Future<int?> getUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_userIdKey);
  }

  static Future<String?> getUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_usernameKey);
  }

  static Future<String?> getEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_emailKey);
  }

  static Future<String?> getFullName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_fullNameKey);
  }

  static Future<void> _setSession({required String token, required int userId, String? username, String? email, String? fullName}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setInt(_userIdKey, userId);
    if (username != null) await prefs.setString(_usernameKey, username);
    if (email != null) await prefs.setString(_emailKey, email);
    if (fullName != null) await prefs.setString(_fullNameKey, fullName);
  }
  
  static Future<void> updateStoredProfile({String? username, String? fullName}) async {
    final prefs = await SharedPreferences.getInstance();
    if (username != null) await prefs.setString(_usernameKey, username);
    if (fullName != null) await prefs.setString(_fullNameKey, fullName);
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userIdKey);
    await prefs.remove(_usernameKey);
    await prefs.remove(_emailKey);
    await prefs.remove(_fullNameKey);
  }

  static Future<bool> hasSession() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  static Future<void> logout() async {
    final token = await getToken();
    final userId = await getUserId();

    print('[LOGOUT] Initiating logout for userId: $userId');
    
    if (token == null) {
      await clearSession();
      return;
    }

    final headers = {
      'Authorization': 'Bearer $token',
      if (userId != null) 'X-User-Id': userId.toString(),
    };

    try {
      final response = await http.post(Uri.parse('$baseUrl/auth/logout'), headers: headers);
      if (response.statusCode >= 400) {
        // Swallow failures but still clear client session to avoid a stuck login state.
        print('[LOGOUT] Server logout returned ${response.statusCode}, but clearing local session');
      }
    } catch (e) {
      print('[LOGOUT] Network error during logout: $e');
    } finally {
      await clearSession();
      print('[LOGOUT] Local session cleared');
    }
  }

  static Future<List<Post>> getPosts() async {
    final token = await getToken();
    if (token == null) throw Exception('Not authenticated');

    print('\n========== FETCHING POSTS ==========');
    final response = await http.get(
      Uri.parse('$baseUrl/social/posts/explore?page=0&size=20'),
      headers: {'Authorization': 'Bearer $token'},
    );

    print('Response Status: ${response.statusCode}');
    print('Response Body: ${response.body}');

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);

      // Accept both Spring Page responses and bare lists.
      if (decoded is Map<String, dynamic> && decoded['content'] is List) {
        final List<dynamic> data = decoded['content'] as List;
        print('Found ${data.length} posts in Page response');
        return data.map((json) => Post.fromJson(json as Map<String, dynamic>)).toList();
      }

      if (decoded is List) {
        print('Found ${decoded.length} posts in List response');
        return decoded.map((json) => Post.fromJson(json as Map<String, dynamic>)).toList();
      }

      throw Exception('Unexpected posts response');
    }

    final message = _extractErrorMessage(response, 'Failed to load posts (code ${response.statusCode})');
    throw Exception(message);
  }

  static Future<String> uploadImage(String filePath) async {
    final token = await getToken();
    if (token == null) throw Exception('Not authenticated');

    print('\n========== UPLOADING FILE ==========');
    print('File path: $filePath');

    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/social/files/upload'));
    request.headers['Authorization'] = 'Bearer $token';
    request.files.add(await http.MultipartFile.fromPath('file', filePath));

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    print('Upload Status: ${response.statusCode}');
    print('Upload Response: ${response.body}');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final fileUrl = data['fileUrl'] as String;
      final fullUrl = '$baseUrl/social$fileUrl';
      print('Full URL: $fullUrl');
      return fullUrl;
    }

    final message = _extractErrorMessage(response, 'Failed to upload file (code ${response.statusCode})');
    throw Exception(message);
  }

  static Future<Post> createPost(String content, List<String> imageUrls) async {
    final token = await getToken();
    if (token == null) throw Exception('Not authenticated');

    final response = await http.post(
      Uri.parse('$baseUrl/social/posts'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: json.encode({
        'content': content.trim(),
        'imageUrls': imageUrls,
        'isPublic': true,
      }),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return Post.fromJson(data as Map<String, dynamic>);
    }

    final message = _extractErrorMessage(response, 'Failed to create post (code ${response.statusCode})');
    throw Exception(message);
  }

  static Future<Map<String, dynamic>> login(String email, String password) async {
    print('\n========== MOBILE APP LOGIN ==========');
    print('Email: $email');
    
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'email': email,
        'password': password,
      }),
    );

    print('Response Status: ${response.statusCode}');
    print('Response Body: ${response.body}');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final accessToken = data['accessToken'];
      final userId = data['userId'];
      final username = data['username'];
      final userEmail = data['email'];
      final fullName = data['fullName'];
      
      print('\n[RESPONSE EXTRACTED]');
      print('userId: $userId');
      print('username: $username');
      print('email: $userEmail');
      print('fullName: $fullName');
      
      if (accessToken != null && userId != null) {
        print('\n[STORING IN SHAREDPREFERENCES]');
        await _setSession(
          token: accessToken,
          userId: userId is int ? userId : int.parse(userId.toString()),
          username: username,
          email: userEmail,
          fullName: fullName,
        );
        print('Stored successfully');
      }
      return data;
    } else {
      final fallback = (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 400)
          ? 'Invalid email or password'
          : 'Login failed (code ${response.statusCode})';
      final message = _extractErrorMessage(response, fallback);
      throw Exception(message);
    }
  }

  static Future<Map<String, dynamic>> register(String username, String email, String password, String fullName) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'username': username,
        'email': email,
        'password': password,
        'fullName': fullName,
      }),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final accessToken = data['accessToken'];
      final userId = data['userId'];
      final username = data['username'];
      final userEmail = data['email'];
      final userFullName = data['fullName'];
      if (accessToken != null && userId != null) {
        await _setSession(
          token: accessToken,
          userId: userId is int ? userId : int.parse(userId.toString()),
          username: username,
          email: userEmail,
          fullName: userFullName,
        );
      }
      return data;
    } else {
      String fallback;
      if (response.statusCode == 409) {
        fallback = 'Account already exists';
      } else if (response.statusCode == 400) {
        fallback = 'Invalid signup details, please check your info';
      } else {
        fallback = 'Signup failed (code ${response.statusCode})';
      }
      final message = _extractErrorMessage(response, fallback);
      throw Exception(message);
    }
  }

  static Future<Map<String, dynamic>> getMyProfile() async {
    final token = await getToken();
    if (token == null) throw Exception('Not authenticated');

    print('\n========== MOBILE APP GETMYPROFILE ==========');
    print('Calling: $baseUrl/social/profiles/me');
    
    final response = await http.get(
      Uri.parse('$baseUrl/social/profiles/me'),
      headers: {'Authorization': 'Bearer $token'},
    );

    print('Response Status: ${response.statusCode}');
    print('Response Body: ${response.body}');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      print('\n[PROFILE FETCHED]');
      print('userId: ${data['userId']}');
      print('username: ${data['username']}');
      print('email: ${data['email']}');
      print('fullName: ${data['fullName']}');
      return data;
    } else {
      final message = _extractErrorMessage(response, 'Failed to load profile');
      throw Exception(message);
    }
  }

  static Future<Map<String, dynamic>> updateMyProfile({
    String? username,
    String? fullName,
    String? bio,
    String? profilePictureUrl,
    String? location,
    String? website,
  }) async {
    final token = await getToken();
    if (token == null) throw Exception('Not authenticated');

    final body = <String, dynamic>{};
    if (username != null) body['username'] = username;
    if (fullName != null) body['fullName'] = fullName;
    if (bio != null) body['bio'] = bio;
    if (profilePictureUrl != null) body['profilePictureUrl'] = profilePictureUrl;
    if (location != null) body['location'] = location;
    if (website != null) body['website'] = website;

    print('\n========== UPDATE MY PROFILE ==========');
    print('Calling: $baseUrl/social/profiles/me');
    print('Request Body: ${json.encode(body)}');
    print('Token: ${token.substring(0, 20)}...');

    final response = await http.put(
      Uri.parse('$baseUrl/social/profiles/me'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: json.encode(body),
    );

    print('Response Status: ${response.statusCode}');
    print('Response Body: ${response.body}');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      print('[PROFILE UPDATE SUCCESS]');
      print('Updated username: ${data['username']}');
      print('Updated fullName: ${data['fullName']}');
      return data;
    } else {
      final message = _extractErrorMessage(response, 'Failed to update profile');
      throw Exception(message);
    }
  }

  static Future<List<Post>> getUserPosts(int userId) async {
    final token = await getToken();
    if (token == null) throw Exception('Not authenticated');

    print('\n========== FETCHING USER POSTS ==========');
    final response = await http.get(
      Uri.parse('$baseUrl/social/posts/user/$userId?page=0&size=50'),
      headers: {'Authorization': 'Bearer $token'},
    );

    print('Response Status: ${response.statusCode}');
    print('Response Body: ${response.body}');

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);

      if (decoded is Map<String, dynamic> && decoded['content'] is List) {
        final List<dynamic> data = decoded['content'] as List;
        print('Found ${data.length} user posts in Page response');
        return data.map((json) => Post.fromJson(json as Map<String, dynamic>)).toList();
      }

      if (decoded is List) {
        print('Found ${decoded.length} user posts in List response');
        return decoded.map((json) => Post.fromJson(json as Map<String, dynamic>)).toList();
      }

      throw Exception('Unexpected user posts response');
    }

    final message = _extractErrorMessage(response, 'Failed to load user posts (code ${response.statusCode})');
    throw Exception(message);
  }
}