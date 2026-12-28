import '../core/api/api_client.dart';
import '../core/api/token_store.dart';
import '../models/user.dart';

class AuthRepository {
  const AuthRepository(this._api);

  final ApiClient _api;

  Future<User> login(String email, String password) =>
      _authenticate('/auth/login', {'email': email, 'password': password});

  Future<User> register(String nickname, String email, String password) => _authenticate(
    '/auth/register',
    {'nickname': nickname, 'email': email, 'password': password, 'confirm_password': password},
  );

  Future<User> _authenticate(String path, Json body) async {
    final data = await _api.post(path, body: {...body, 'issue_refresh_token': true});
    final user = User.fromJson(data['user'] as Json);
    await _api.setSession(
      StoredSession(
        accessToken: data['access_token'] as String,
        refreshToken: data['refresh_token'] as String?,
        user: user,
      ),
    );
    return user;
  }

  Future<User> me() async => _remember(User.fromJson(await _api.getObject('/auth/me')));

  Future<User> updateProfile({required String nickname, required String bio}) async => _remember(
    User.fromJson(await _api.put('/auth/me', body: {'nickname': nickname, 'bio': bio})),
  );

  /// 個人資料與憑證一起存放，離線開啟 App 時仍知道目前是誰。
  Future<User> _remember(User user) async {
    final session = _api.session;
    if (session != null) {
      await _api.setSession(
        StoredSession(
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
          user: user,
        ),
      );
    }
    return user;
  }

  Future<ProfileStats> stats() async =>
      ProfileStats.fromJson(await _api.getObject('/auth/me/stats'));

  Future<void> changePassword(String current, String replacement) =>
      _api.put('/auth/password', body: {'current_password': current, 'new_password': replacement});

  Future<void> logoutEverywhere() => _api.post('/auth/logout-all');

  Future<void> deleteAccount(String password) =>
      _api.post('/auth/me/delete', body: {'password': password});

  /// 通知後端讓這次登入失效。離線時也要能登出，因此失敗不影響本機。
  Future<void> logout() async {
    try {
      await _api.post('/auth/logout', timeout: const Duration(seconds: 4));
    } catch (_) {}
  }
}
