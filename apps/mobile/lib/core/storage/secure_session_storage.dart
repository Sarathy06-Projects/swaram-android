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
  StoredSession? _cachedSession;
  bool _sessionLoaded = false;
  Future<StoredSession?>? _sessionRead;
  int _sessionRevision = 0;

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
    final revision = ++_sessionRevision;
    _sessionRead = null;
    _sessionLoaded = false;
    await _storage.write(
      key: _sessionKey,
      value: jsonEncode(session.toJson()),
    );
    if (revision == _sessionRevision) {
      _cachedSession = session;
      _sessionLoaded = true;
    }
  }

  Future<StoredSession?> readSession() {
    if (_sessionLoaded) return Future.value(_cachedSession);
    return _sessionRead ??= _readSession(_sessionRevision);
  }

  Future<StoredSession?> _readSession(int revision) async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      final session = raw == null || raw.isEmpty
          ? null
          : StoredSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (revision == _sessionRevision) {
        _cachedSession = session;
        _sessionLoaded = true;
      }
      return revision == _sessionRevision ? session : _cachedSession;
    } on FormatException {
      if (revision == _sessionRevision) await clearSession();
      return null;
    } catch (_) {
      return null;
    } finally {
      if (revision == _sessionRevision) _sessionRead = null;
    }
  }

  Future<void> clearSession() async {
    ++_sessionRevision;
    _sessionRead = null;
    _cachedSession = null;
    _sessionLoaded = true;
    try {
      await _storage.delete(key: _sessionKey);
    } catch (_) {
      _sessionLoaded = false;
      rethrow;
    }
  }
}
