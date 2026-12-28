import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/loadable.dart';
import '../../data/auth_repository.dart';
import '../../models/user.dart';

enum SessionStatus { restoring, signedOut, signedIn }

class AuthController extends SafeNotifier {
  AuthController({required this._api, required this._repository}) {
    _api.onSessionExpired = _expire;
  }

  final ApiClient _api;
  final AuthRepository _repository;

  SessionStatus _status = SessionStatus.restoring;
  User? _user;
  String? _notice;

  SessionStatus get status => _status;
  User? get user => _user;

  /// 顯示在登入頁上方的說明，例如登入逾時。
  String? get notice => _notice;

  /// 啟動時恢復登入。
  ///
  /// 有存過個人資料就直接進入，離線也能開啟；背景再向後端確認。
  /// 只有後端明確拒絕憑證時才登出，斷線不會讓使用者被登出（2.x 會）。
  Future<void> restore() async {
    final session = await _api.restoreSession();
    if (session == null) return _settle(SessionStatus.signedOut);

    if (session.user != null) {
      _user = session.user;
      _settle(SessionStatus.signedIn);
      try {
        _user = await _repository.me();
        notifyListeners();
      } on ApiException {
        // 逾時由 onSessionExpired 處理；其餘是暫時性的連線問題。
      }
      return;
    }

    // 從 2.x 升級：只有 token，沒有個人資料，必須先問後端是誰。
    try {
      _user = await _repository.me();
      _settle(SessionStatus.signedIn);
    } on ApiException catch (error) {
      if (error.kind != ApiErrorKind.sessionExpired) {
        _notice = error.message;
        _settle(SessionStatus.signedOut);
      }
    }
  }

  Future<void> login(String email, String password) async =>
      _enter(await _repository.login(email, password));

  Future<void> register(String nickname, String email, String password) async =>
      _enter(await _repository.register(nickname, email, password));

  Future<void> updateProfile({required String nickname, required String bio}) async {
    _user = await _repository.updateProfile(nickname: nickname, bio: bio);
    notifyListeners();
  }

  Future<void> changePassword(String current, String replacement) =>
      _repository.changePassword(current, replacement);

  Future<void> logout() async {
    await _repository.logout();
    await _leave();
  }

  Future<void> logoutEverywhere() async {
    await _repository.logoutEverywhere();
    await _leave(notice: '已登出所有裝置');
  }

  Future<void> deleteAccount(String password) async {
    await _repository.deleteAccount(password);
    await _leave(notice: '帳號與所有內容已刪除');
  }

  void _enter(User user) {
    _user = user;
    _notice = null;
    _settle(SessionStatus.signedIn);
  }

  Future<void> _leave({String? notice}) async {
    await _api.clearSession();
    _user = null;
    _notice = notice;
    _settle(SessionStatus.signedOut);
  }

  void _expire() {
    if (_status == SessionStatus.signedOut) return;
    _user = null;
    _notice = ApiException.sessionExpired.message;
    _settle(SessionStatus.signedOut);
  }

  void _settle(SessionStatus status) {
    _status = status;
    notifyListeners();
  }
}
