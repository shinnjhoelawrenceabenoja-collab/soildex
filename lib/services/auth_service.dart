import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/mock_data.dart';

const String _apiBaseUrl = String.fromEnvironment(
  'SOILDEX_API_URL',
  defaultValue: 'http://localhost:8000',
);

class AuthService {
  AuthService._();

  static const String _tokenKey = 'soildex.auth.token.v1';
  static const String _userKey = 'soildex.auth.user.v1';
  static String? accessToken;
  static SharedPreferences? _preferences;

  static Future<void> initialize() async {
    _preferences = await SharedPreferences.getInstance();
    accessToken = _preferences!.getString(_tokenKey);
    final savedUser = _preferences!.getString(_userKey);
    if (accessToken != null && savedUser != null) {
      final user = Map<String, Object?>.from(jsonDecode(savedUser) as Map);
      currentUser = _userFromJson(user);
    }
  }

  static Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    await _ensureInitialized();
    final response = await http
        .post(
          Uri.parse('$_apiBaseUrl/auth/login'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 10));
    return _saveSession(response);
  }

  static Future<AppUser> register({
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    await _ensureInitialized();
    final response = await http
        .post(
          Uri.parse('$_apiBaseUrl/auth/register'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'full_name': name.trim(),
            'email': email.trim(),
            'password': password,
            'role': role,
          }),
        )
        .timeout(const Duration(seconds: 10));
    return _saveSession(response);
  }

  static Future<void> signOut() async {
    accessToken = null;
    await _preferences?.remove(_tokenKey);
    await _preferences?.remove(_userKey);
    currentUser = const AppUser(
      id: '',
      name: 'SoilDex user',
      email: '',
      role: 'user',
    );
  }

  static Future<void> _ensureInitialized() async {
    if (_preferences == null) {
      await initialize();
    }
  }

  static Future<AppUser> _saveSession(http.Response response) async {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthServiceException(_errorMessage(response));
    }

    late final Map<String, Object?> body;
    try {
      body = Map<String, Object?>.from(jsonDecode(response.body) as Map);
    } on FormatException {
      throw const AuthServiceException(
        'The server returned invalid account data.',
      );
    } on TypeError {
      throw const AuthServiceException(
        'The server returned invalid account data.',
      );
    }
    final userObject = body['user'];
    if (userObject is! Map) {
      throw const AuthServiceException(
        'The server response did not include a user.',
      );
    }
    final userData = Map<String, Object?>.from(userObject);
    final tokenValue = body['access_token'];
    if (tokenValue is! String || tokenValue.isEmpty) {
      throw const AuthServiceException(
        'The server response did not include a valid access token.',
      );
    }

    late final AppUser user;
    try {
      user = _userFromJson(userData);
    } on TypeError {
      throw const AuthServiceException(
        'The server returned invalid account data.',
      );
    }
    accessToken = tokenValue;
    currentUser = user;
    await _preferences?.setString(_tokenKey, tokenValue);
    await _preferences?.setString(_userKey, jsonEncode(userData));
    return user;
  }

  static AppUser _userFromJson(Map<String, Object?> json) => AppUser(
    id: json['id']! as String,
    name: json['name']! as String,
    email: json['email']! as String,
    role: json['role']! as String,
  );

  static String _errorMessage(http.Response response) {
    try {
      final body = jsonDecode(response.body);
      final detail = body is Map<String, dynamic> ? body['detail'] : null;
      if (detail is String && detail.isNotEmpty) {
        return detail;
      }
      if (detail is List) {
        return detail
            .map((item) => item is Map ? item['msg'] : item)
            .whereType<String>()
            .join(' ');
      }
    } on FormatException {
      return 'The server returned an invalid response (${response.statusCode}).';
    }
    return 'Request failed (${response.statusCode}).';
  }
}

class AuthServiceException implements Exception {
  const AuthServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
