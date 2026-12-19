import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:minepro_app/config/api_config.dart';
import 'package:minepro_app/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int statusCode;
  final Map<String, dynamic>? data;

  const ApiException(this.message, {this.statusCode = 0, this.data});

  @override
  String toString() => message;
}

class FriendRequestsBundle {
  final List<FriendRequestItem> incoming;
  final List<FriendRequestItem> outgoing;

  const FriendRequestsBundle({
    required this.incoming,
    required this.outgoing,
  });
}

class AuthResult {
  final UserProfile? user;
  final bool requiresVerification;
  final String email;
  final int resendsRemaining;
  final int retryAfterSeconds;

  const AuthResult({
    this.user,
    required this.requiresVerification,
    required this.email,
    this.resendsRemaining = 3,
    this.retryAfterSeconds = 0,
  });
}

class ApiClient {
  static const _tokenKey = 'minepro_access_token';
  static const _introDismissedKey = 'minepro_intro_dismissed';
  String? _token;

  String? get token => _token;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;

  Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  Future<void> saveToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  Future<void> clearToken() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  Future<bool> isIntroDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_introDismissedKey) ?? false;
  }

  Future<void> setIntroDismissed(bool dismissed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_introDismissedKey, dismissed);
  }

  Map<String, String> _headers({bool jsonBody = true}) {
    final headers = <String, String>{
      HttpHeaders.acceptHeader: 'application/json',
    };
    if (jsonBody) {
      headers[HttpHeaders.contentTypeHeader] = 'application/json; charset=UTF-8';
    }
    if (_token != null && _token!.isNotEmpty) {
      headers[HttpHeaders.authorizationHeader] = 'Bearer $_token';
    }
    return headers;
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final Map<String, dynamic> decoded = response.body.isNotEmpty
        ? (jsonDecode(response.body) as Map<String, dynamic>)
        : <String, dynamic>{};

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final errorMessage =
        (decoded['error'] ?? 'Request gagal (${response.statusCode})')
            .toString();
    throw ApiException(
      errorMessage,
      statusCode: response.statusCode,
      data: decoded,
    );
  }

  Future<AuthResult> register({
    required String username,
    required String email,
    required String password,
    required String fullName,
    String jobTitle = '',
    String companyName = '',
    String siteLocation = '',
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/register'),
      headers: _headers(),
      body: jsonEncode({
        'username': username,
        'email': email,
        'password': password,
        'full_name': fullName,
        'job_title': jobTitle,
        'company_name': companyName,
        'site_location': siteLocation,
      }),
    );
    final data = _decodeResponse(res);
    if (data['requires_verification'] == true) {
      return AuthResult(
        requiresVerification: true,
        email: (data['email'] ?? email).toString(),
        resendsRemaining: (data['resends_remaining'] as num?)?.toInt() ?? 3,
        retryAfterSeconds: (data['cooldown_seconds'] as num?)?.toInt() ?? 60,
      );
    }
    await saveToken(data['access_token'] as String);
    await setIntroDismissed(false);
    final user = UserProfile.fromJson(data['user'] as Map<String, dynamic>);
    return AuthResult(
      user: user,
      requiresVerification: false,
      email: user.email,
    );
  }

  Future<AuthResult> login({
    required String identifier,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/login'),
      headers: _headers(),
      body: jsonEncode({
        'identifier': identifier,
        'password': password,
      }),
    );
    if (res.statusCode == 403 && res.body.isNotEmpty) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      if (decoded['requires_verification'] == true) {
        return AuthResult(
          requiresVerification: true,
          email: (decoded['email'] ?? '').toString(),
          resendsRemaining:
              (decoded['resends_remaining'] as num?)?.toInt() ?? 3,
          retryAfterSeconds:
              (decoded['retry_after_seconds'] as num?)?.toInt() ?? 0,
        );
      }
    }
    final data = _decodeResponse(res);
    await saveToken(data['access_token'] as String);
    final user = UserProfile.fromJson(data['user'] as Map<String, dynamic>);
    return AuthResult(
      user: user,
      requiresVerification: false,
      email: user.email,
    );
  }

  Future<UserProfile> verifyEmail({
    required String email,
    required String code,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/verify-email'),
      headers: _headers(),
      body: jsonEncode({
        'email': email,
        'code': code,
      }),
    );
    final data = _decodeResponse(res);
    await saveToken(data['access_token'] as String);
    await setIntroDismissed(false);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<({int resendsRemaining, int cooldownSeconds})> resendVerification(
    String email,
  ) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/resend-verification'),
      headers: _headers(),
      body: jsonEncode({'email': email}),
    );
    final data = _decodeResponse(res);
    return (
      resendsRemaining: (data['resends_remaining'] as num?)?.toInt() ?? 0,
      cooldownSeconds: (data['cooldown_seconds'] as num?)?.toInt() ?? 60,
    );
  }

  Future<({int resendsRemaining, int cooldownSeconds, String email})>
      forgotPassword(String email) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/forgot-password'),
      headers: _headers(),
      body: jsonEncode({'email': email}),
    );
    final data = _decodeResponse(res);
    return (
      resendsRemaining: (data['resends_remaining'] as num?)?.toInt() ?? 0,
      cooldownSeconds: (data['cooldown_seconds'] as num?)?.toInt() ?? 60,
      email: (data['email'] ?? email).toString(),
    );
  }

  Future<String> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/reset-password'),
      headers: _headers(),
      body: jsonEncode({
        'email': email,
        'code': code,
        'new_password': newPassword,
      }),
    );
    final data = _decodeResponse(res);
    return (data['message'] ?? 'Password berhasil diubah.').toString();
  }

  Future<UserProfile> fetchMe() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/auth/me'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> fetchUserByUsername(String username) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/users/$username'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> fetchUserByCode(String code) async {
    final cleaned = code.trim().replaceFirst('#', '').toUpperCase();
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/users/code/$cleaned'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> updateProfile({
    required String fullName,
    required String bio,
    required String jobTitle,
    required String companyName,
    required String siteLocation,
    required List<String> certifications,
    String? avatarUrl,
  }) async {
    final res = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/users/me'),
      headers: _headers(),
      body: jsonEncode({
        'full_name': fullName,
        'bio': bio,
        'job_title': jobTitle,
        'company_name': companyName,
        'site_location': siteLocation,
        'certifications': certifications,
        'avatar_url': ?avatarUrl,
      }),
    );
    final data = _decodeResponse(res);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<List<UserProfile>> searchUsers({
    String query = '',
    int limit = 25,
    int offset = 0,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/users/search').replace(
      queryParameters: {
        if (query.isNotEmpty) 'q': query,
        'limit': limit.toString(),
        'offset': offset.toString(),
      },
    );
    final res = await http.get(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    final list = data['users'] as List<dynamic>? ?? const [];
    return list
        .cast<Map<String, dynamic>>()
        .map(UserProfile.fromJson)
        .toList();
  }

  // Friendships & Suggest Friend
  Future<List<UserProfile>> fetchFriendSuggestions({int limit = 15}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/friends/suggestions').replace(
      queryParameters: {'limit': limit.toString()},
    );
    final res = await http.get(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    final list = data['suggestions'] as List<dynamic>? ?? const [];
    return list
        .cast<Map<String, dynamic>>()
        .map(UserProfile.fromJson)
        .toList();
  }

  Future<List<UserProfile>> fetchFriends() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/friends'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    final list = data['friends'] as List<dynamic>? ?? const [];
    return list
        .cast<Map<String, dynamic>>()
        .map(UserProfile.fromJson)
        .toList();
  }

  Future<FriendRequestsBundle> fetchFriendRequests() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/friends/requests'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    final incomingList = data['incoming'] as List<dynamic>? ?? const [];
    final outgoingList = data['outgoing'] as List<dynamic>? ?? const [];
    return FriendRequestsBundle(
      incoming: incomingList
          .cast<Map<String, dynamic>>()
          .map(FriendRequestItem.fromJson)
          .toList(),
      outgoing: outgoingList
          .cast<Map<String, dynamic>>()
          .map(FriendRequestItem.fromJson)
          .toList(),
    );
  }

  Future<String> sendFriendRequest(String userId) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/friends/request/$userId'),
      headers: _headers(),
    );
    final data = _decodeResponse(res);
    return (data['friendship_status'] ?? 'pending_sent').toString();
  }

  Future<String> acceptFriendRequest(String userId) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/friends/requests/$userId/accept'),
      headers: _headers(),
    );
    final data = _decodeResponse(res);
    return (data['friendship_status'] ?? 'accepted').toString();
  }

  Future<void> declineFriendRequest(String userId) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/friends/requests/$userId/decline'),
      headers: _headers(),
    );
    _decodeResponse(res);
  }

  Future<void> removeFriend(String userId) async {
    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/friends/$userId'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(res);
  }

  Future<String> uploadMedia(XFile file) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiConfig.baseUrl}/media/upload'),
    );
    if (_token != null && _token!.isNotEmpty) {
      request.headers[HttpHeaders.authorizationHeader] = 'Bearer $_token';
    }
    final bytes = await file.readAsBytes();
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: file.name,
      ),
    );
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    final data = _decodeResponse(res);
    return (data['url'] ?? '').toString();
  }

  Future<List<PostItem>> fetchFeed({
    String feed = 'friends',
    String category = '',
    String query = '',
    String author = '',
    int limit = 20,
    int offset = 0,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/posts').replace(
      queryParameters: {
        'feed': feed,
        if (category.isNotEmpty) 'category': category,
        if (query.isNotEmpty) 'q': query,
        if (author.isNotEmpty) 'author': author,
        'limit': limit.toString(),
        'offset': offset.toString(),
      },
    );
    final res = await http.get(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    final list = data['posts'] as List<dynamic>? ?? const [];
    return list
        .cast<Map<String, dynamic>>()
        .map(PostItem.fromJson)
        .toList();
  }

  Future<PostItem> createPost({
    required String category,
    required String content,
    String visibility = 'friends',
    List<String> mediaUrls = const [],
    String locationTag = '',
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/posts'),
      headers: _headers(),
      body: jsonEncode({
        'category': category,
        'visibility': visibility,
        'content': content,
        'media_urls': mediaUrls,
        'location_tag': locationTag,
      }),
    );
    final data = _decodeResponse(res);
    return PostItem.fromJson(data['post'] as Map<String, dynamic>);
  }

  Future<PostItem> updatePost({
    required String postId,
    required String category,
    required String content,
    required String visibility,
    required List<String> mediaUrls,
    required String locationTag,
  }) async {
    final res = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/posts/$postId'),
      headers: _headers(),
      body: jsonEncode({
        'category': category,
        'visibility': visibility,
        'content': content,
        'media_urls': mediaUrls,
        'location_tag': locationTag,
      }),
    );
    final data = _decodeResponse(res);
    return PostItem.fromJson(data['post'] as Map<String, dynamic>);
  }

  Future<void> deletePost(String postId) async {
    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/posts/$postId'),
      headers: _headers(jsonBody: false),
    );
    _decodeResponse(res);
  }

  Future<int> setLike(String postId, {required bool like}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/posts/$postId/like');
    final res = like
        ? await http.post(uri, headers: _headers())
        : await http.delete(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    return (data['likes_count'] as num?)?.toInt() ?? 0;
  }

  Future<bool> setBookmark(String postId, {required bool bookmark}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/posts/$postId/bookmark');
    final res = bookmark
        ? await http.post(uri, headers: _headers())
        : await http.delete(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    return data['bookmarked'] == true;
  }

  Future<List<PostItem>> fetchBookmarks({int limit = 20, int offset = 0}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/bookmarks').replace(
      queryParameters: {
        'limit': limit.toString(),
        'offset': offset.toString(),
      },
    );
    final res = await http.get(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    final list = data['posts'] as List<dynamic>? ?? const [];
    return list
        .cast<Map<String, dynamic>>()
        .map(PostItem.fromJson)
        .toList();
  }

  Future<List<CommentItem>> fetchComments(String postId) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/posts/$postId/comments'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    final list = data['comments'] as List<dynamic>? ?? const [];
    return list
        .cast<Map<String, dynamic>>()
        .map(CommentItem.fromJson)
        .toList();
  }

  Future<CommentItem> createComment(String postId, String content) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/posts/$postId/comments'),
      headers: _headers(),
      body: jsonEncode({'content': content}),
    );
    final data = _decodeResponse(res);
    return CommentItem.fromJson(data['comment'] as Map<String, dynamic>);
  }

  // Friend-only WhatsApp-style chat
  Uri? get webSocketUri {
    final tok = _token;
    if (tok == null || tok.isEmpty) return null;
    final base = Uri.parse(ApiConfig.baseUrl);
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    return base.replace(
      scheme: scheme,
      path: '${base.path}/ws',
      queryParameters: {'token': tok},
    );
  }

  Future<(List<ChatThreadItem>, int)> fetchChatThreads() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/chats'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    final list = data['threads'] as List<dynamic>? ?? const [];
    final threads = list
        .cast<Map<String, dynamic>>()
        .map(ChatThreadItem.fromJson)
        .toList();
    final totalUnread = (data['total_unread'] as num?)?.toInt() ?? 0;
    return (threads, totalUnread);
  }

  Future<List<ChatMessageItem>> fetchChatMessages(
    String friendId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/chats/$friendId/messages').replace(
      queryParameters: {
        'limit': limit.toString(),
        'offset': offset.toString(),
      },
    );
    final res = await http.get(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    final list = data['messages'] as List<dynamic>? ?? const [];
    return list
        .cast<Map<String, dynamic>>()
        .map(ChatMessageItem.fromJson)
        .toList();
  }

  Future<ChatMessageItem> sendChatMessage(
    String friendId, {
    String body = '',
    String mediaUrl = '',
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/chats/$friendId/messages'),
      headers: _headers(),
      body: jsonEncode({
        'body': body,
        'media_url': mediaUrl,
      }),
    );
    final data = _decodeResponse(res);
    return ChatMessageItem.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<void> markChatRead(String friendId) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/chats/$friendId/read'),
      headers: _headers(),
    );
    _decodeResponse(res);
  }

  Future<void> registerPushToken({
    required String token,
    required String platform,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/notifications/tokens'),
      headers: _headers(),
      body: jsonEncode({
        'token': token,
        'platform': platform,
      }),
    );
    _decodeResponse(res);
  }

  Future<void> unregisterPushToken(String token) async {
    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/notifications/tokens'),
      headers: _headers(),
      body: jsonEncode({'token': token}),
    );
    _decodeResponse(res);
  }
}
