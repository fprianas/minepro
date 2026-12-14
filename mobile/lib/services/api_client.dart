import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:minepro_app/config/api_config.dart';
import 'package:minepro_app/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int statusCode;

  const ApiException(this.message, {this.statusCode = 0});

  @override
  String toString() => message;
}

class ApiClient {
  static const _tokenKey = 'minepro_access_token';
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
    throw ApiException(errorMessage, statusCode: response.statusCode);
  }

  Future<UserProfile> register({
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
    await saveToken(data['access_token'] as String);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> login({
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
    final data = _decodeResponse(res);
    await saveToken(data['access_token'] as String);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> fetchMe() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/auth/me'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<List<PostItem>> fetchFeed({
    String category = '',
    String query = '',
    int limit = 20,
    int offset = 0,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/posts').replace(
      queryParameters: {
        if (category.isNotEmpty) 'category': category,
        if (query.isNotEmpty) 'q': query,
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
    String locationTag = '',
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/posts'),
      headers: _headers(),
      body: jsonEncode({
        'category': category,
        'content': content,
        'location_tag': locationTag,
      }),
    );
    final data = _decodeResponse(res);
    return PostItem.fromJson(data['post'] as Map<String, dynamic>);
  }

  Future<int> setLike(String postId, {required bool like}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/posts/$postId/like');
    final res = like
        ? await http.post(uri, headers: _headers())
        : await http.delete(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res);
    return (data['likes_count'] as num?)?.toInt() ?? 0;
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
}
