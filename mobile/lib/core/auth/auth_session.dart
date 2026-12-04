import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final authSessionProvider = Provider<AuthSession>((ref) {
  final session = AuthSession(const FlutterSecureStorage());
  ref.onDispose(session.dispose);
  return session;
});

class AuthSession extends ChangeNotifier {
  AuthSession(this._storage);

  final FlutterSecureStorage _storage;
  static const _key = 'access_token';
  String? _token;
  Timer? _expiry;
  Future<void>? _pendingRemoval;
  String? get token => _token;

  DateTime _expiresAt(String token) {
    final parts = token.split('.');
    if (parts.length == 3) {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is Map && payload['exp'] is int) {
        return DateTime.fromMillisecondsSinceEpoch(
          (payload['exp'] as int) * 1000,
          isUtc: true,
        );
      }
    }
    throw const FormatException('Invalid JWT');
  }

  Future<void> restore() async {
    final saved = await _storage.read(key: _key);
    if (saved == null) return;
    try {
      final expiry = _expiresAt(saved);
      if (expiry.isAfter(DateTime.now())) {
        _activate(saved, expiry);
        return;
      }
    } on FormatException {
      // Discard unreadable sessions from earlier installs.
    }
    await _storage.delete(key: _key);
  }

  Future<void> save(String token) async {
    await _pendingRemoval;
    final expiry = _expiresAt(token);
    if (!expiry.isAfter(DateTime.now())) {
      throw const FormatException('Expired JWT');
    }
    await _storage.write(key: _key, value: token);
    _activate(token, expiry);
  }

  void _activate(String token, DateTime expiry) {
    _expiry?.cancel();
    _token = token;
    _expiry = Timer(expiry.difference(DateTime.now()), _clear);
    notifyListeners();
  }

  void _clear() {
    _expiry?.cancel();
    _token = null;
    notifyListeners();
  }

  Future<void> logout() async {
    await _storage.delete(key: _key);
    _clear();
  }

  Future<void> invalidate(String rejectedToken) async {
    if (_token != rejectedToken) return;
    final removal = _storage.delete(key: _key);
    _pendingRemoval = removal;
    _clear();
    try {
      await removal;
    } finally {
      _pendingRemoval = null;
    }
  }

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }
}
