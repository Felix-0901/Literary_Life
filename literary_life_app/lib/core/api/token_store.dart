import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../models/user.dart';

/// 一次登入的憑證。從 2.x 升級的使用者只有 [accessToken]，沒有 [refreshToken]。
class StoredSession {
  const StoredSession({required this.accessToken, this.refreshToken, this.user});

  final String accessToken;
  final String? refreshToken;
  final User? user;
}

abstract interface class TokenStore {
  Future<StoredSession?> read();
  Future<void> write(StoredSession session);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  // 沿用 2.x 的鍵名，升級後不必重新登入。
  static const _accessKey = 'auth_token';
  static const _refreshKey = 'refresh_token';
  static const _userKey = 'user_profile';

  @override
  Future<StoredSession?> read() async {
    try {
      final access = await _storage.read(key: _accessKey);
      if (access == null) return null;
      final user = await _storage.read(key: _userKey);
      return StoredSession(
        accessToken: access,
        refreshToken: await _storage.read(key: _refreshKey),
        user: user == null ? null : User.fromJson(jsonDecode(user) as Map<String, dynamic>),
      );
    } catch (_) {
      // 系統金鑰遺失（還原備份、舊版加密格式）時無法解密，只能請使用者重新登入。
      return null;
    }
  }

  @override
  Future<void> write(StoredSession session) async {
    await _storage.write(key: _accessKey, value: session.accessToken);
    await _storage.write(key: _refreshKey, value: session.refreshToken);
    final user = session.user;
    await _storage.write(key: _userKey, value: user == null ? null : jsonEncode(user.toJson()));
  }

  @override
  Future<void> clear() async {
    for (final key in const [_accessKey, _refreshKey, _userKey]) {
      await _storage.delete(key: key);
    }
  }
}
