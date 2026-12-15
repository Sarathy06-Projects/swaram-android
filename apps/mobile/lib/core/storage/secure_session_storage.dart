import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredSession {
  const StoredSession({
    required this.token,
    required this.expiresAt,
    required this.userId,
    required this.email,
    this.displayName,
    this.avatarUrl,
  });

  final String token;
  final String expiresAt;
  final String userId;
  final String email;
  final String? displayName;
  final String? avatarUrl;

  Map<String, dynamic> toJson() => {
        'token': token,
        'expiresAt': expiresAt,
        'userId': userId,
        'email': email,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
      };

  factory StoredSession.fromJson(Map<String, dynamic> json) => StoredSession(
        token: json['token'] as String,
        expiresAt: json['expiresAt'] as String,
        userId: json['userId'] as String,
        email: json['email'] as String,
        displayName: json['displayName'] as String?,
        avatarUrl: json['avatarUrl'] as String?,
      );
}

class SecureSessionStorage {
  SecureSessionStorage([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;
  static const _sessionKey = 'svaram_session_v1';

  Future<void> saveValue(String key, String value) async {
    await _storage.write(key: key, value: value);
  }

  Future<String?> readValue(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeValue(String key, String value) => saveValue(key, value);

  Future<void> saveSession(StoredSession session) async {
    await _storage.write(
      key: _sessionKey,
      value: jsonEncode(session.toJson()),
    );
  }

  Future<StoredSession?> readSession() async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return StoredSession.fromJson(decoded);
    } on FormatException {
      await clearSession();
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearSession() async {
    await _storage.delete(key: _sessionKey);
  }
}
