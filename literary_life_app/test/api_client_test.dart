import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:literary_life_app/core/api/api_client.dart';
import 'package:literary_life_app/core/api/api_exception.dart';
import 'package:literary_life_app/core/api/token_store.dart';

import 'support/fake_backend.dart';

Matcher failsWith(ApiErrorKind kind, [String? message]) => throwsA(
  isA<ApiException>()
      .having((error) => error.kind, 'kind', kind)
      .having((error) => error.message, 'message', message ?? anything),
);

ApiClient clientWith(
  FutureOr<http.Response> Function(http.Request request) handler, {
  StoredSession? session = signedIn,
}) => ApiClient(
  tokens: MemoryTokenStore(session),
  baseUri: Uri.parse('https://api.test'),
  httpClient: MockClient((request) async => handler(request)),
);

String? bearer(http.Request request) => request.headers['Authorization'];

void main() {
  test('查詢參數會正確編碼，「#123456」不會被當成網址片段', () async {
    late Uri requested;
    final api = clientWith((request) {
      requested = request.url;
      return jsonResponse(<Object>[]);
    });
    await api.restoreSession();
    await api.getList('/friends/search', query: {'q': '#123456', 'empty': '', 'none': null});
    expect(requested.path, '/api/friends/search');
    expect(requested.queryParameters, {'q': '#123456'});
  });

  test('token 過期時換發一次並重送原本的請求', () async {
    var refreshes = 0;
    final api = clientWith((request) {
      if (request.url.path.endsWith('/auth/refresh')) {
        refreshes++;
        return jsonResponse({'access_token': 'access-2', 'refresh_token': 'refresh-2'});
      }
      return bearer(request) == 'Bearer access-2'
          ? jsonResponse({'ok': true})
          : errorResponse(401, '登入已失效');
    });
    await api.restoreSession();

    final results = await Future.wait([for (var i = 0; i < 4; i++) api.getObject('/auth/me')]);

    expect(results, everyElement({'ok': true}));
    expect(refreshes, 1, reason: '同時失敗的請求應該共用同一次換發');
    final stored = await api.tokens.read();
    expect(stored!.refreshToken, 'refresh-2');
    expect(stored.user!.nickname, testUser.nickname);
  });

  test('無法換發時清除憑證並通知登入逾時', () async {
    final api = clientWith((_) => errorResponse(401, '登入已失效'));
    var expired = 0;
    api.onSessionExpired = () => expired++;
    await api.restoreSession();
    await expectLater(api.getObject('/auth/me'), failsWith(ApiErrorKind.sessionExpired));
    expect(expired, 1);
    expect(await api.tokens.read(), isNull);
  });

  test('換發途中斷線不會把使用者登出', () async {
    final api = clientWith((request) {
      if (request.url.path.endsWith('/auth/refresh')) throw http.ClientException('offline');
      return errorResponse(401, '登入已失效');
    });
    await api.restoreSession();
    await expectLater(api.getObject('/auth/me'), failsWith(ApiErrorKind.network));
    expect(await api.tokens.read(), isNotNull);
  });

  test('另一個分頁已經換發過時，直接使用新的憑證', () async {
    final store = MemoryTokenStore(signedIn);
    final api = ApiClient(
      tokens: store,
      baseUri: Uri.parse('https://api.test'),
      httpClient: MockClient((request) async {
        expect(request.url.path, isNot(endsWith('/auth/refresh')));
        return bearer(request) == 'Bearer from-other-tab'
            ? jsonResponse({'ok': true})
            : errorResponse(401, '登入已失效');
      }),
    );
    await api.restoreSession();
    store.session = const StoredSession(accessToken: 'from-other-tab', refreshToken: 'r');
    expect(await api.getObject('/auth/me'), {'ok': true});
  });

  test('登入失敗的 401 顯示後端訊息，而不是登入逾時', () async {
    final api = clientWith((_) => errorResponse(401, '帳號或密碼錯誤'), session: null);
    await expectLater(api.post('/auth/login'), failsWith(ApiErrorKind.rejected, '帳號或密碼錯誤'));
  });

  test('各種失敗都轉成可以顯示的訊息', () async {
    final html = clientWith((_) => http.Response('<html>502</html>', 502));
    await expectLater(html.getObject('/x'), failsWith(ApiErrorKind.server));

    final offline = clientWith((_) => throw http.ClientException('SocketException: failed'));
    await expectLater(
      offline.getObject('/x'),
      failsWith(ApiErrorKind.network, ApiException.network.message),
    );

    final slow = clientWith((_) => Completer<http.Response>().future);
    await expectLater(
      slow.post('/x', timeout: const Duration(milliseconds: 5)),
      failsWith(ApiErrorKind.timeout),
    );
  });

  test('只有後端的維護回應會進入維護模式，反向代理的 503 不會', () async {
    final messages = <String>[];
    final maintenance = clientWith((_) => jsonResponse({'detail': '服務維護中', 'message': '今晚升級'}, 503))
      ..onMaintenance = messages.add;
    await expectLater(maintenance.getObject('/x'), failsWith(ApiErrorKind.maintenance, '今晚升級'));

    final proxy = clientWith((_) => http.Response('Service Unavailable', 503))
      ..onMaintenance = messages.add;
    await expectLater(proxy.getObject('/x'), failsWith(ApiErrorKind.server));
    expect(messages, ['今晚升級']);
  });
}
