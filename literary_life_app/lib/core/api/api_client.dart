import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exception.dart';
import 'token_store.dart';

typedef Json = Map<String, dynamic>;

/// 與後端溝通的唯一出口：附上憑證、換發逾時的 token、套用逾時，並統一錯誤型別。
class ApiClient {
  ApiClient({required this.tokens, http.Client? httpClient, Uri? baseUri})
    : _http = httpClient ?? http.Client(),
      _baseUri = baseUri ?? ApiConfig.baseUri;

  static const defaultTimeout = Duration(seconds: 15);

  final TokenStore tokens;
  final http.Client _http;
  final Uri _baseUri;

  StoredSession? _session;
  Future<bool>? _refreshing;

  /// 憑證已無法換發，需要重新登入。
  void Function()? onSessionExpired;

  /// 後端回報正在維護。
  void Function(String message)? onMaintenance;

  StoredSession? get session => _session;

  Future<StoredSession?> restoreSession() async => _session = await tokens.read();

  Future<void> setSession(StoredSession session) async {
    _session = session;
    await tokens.write(session);
  }

  Future<void> clearSession() async {
    _session = null;
    await tokens.clear();
  }

  Future<Json> getObject(String path, {Map<String, Object?> query = const {}}) async =>
      await _send('GET', path, query: query) as Json;

  Future<List<Json>> getList(String path, {Map<String, Object?> query = const {}}) async =>
      (await _send('GET', path, query: query) as List).cast<Json>();

  Future<Json> post(String path, {Object? body, Duration timeout = defaultTimeout}) async =>
      await _send('POST', path, body: body, timeout: timeout) as Json? ?? const {};

  Future<Json> put(String path, {Object? body}) async =>
      await _send('PUT', path, body: body) as Json? ?? const {};

  Future<void> delete(String path) => _send('DELETE', path);

  Future<Json> upload(
    String path, {
    required String field,
    required String filename,
    required Uint8List bytes,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final result = await _authorized(
      () =>
          http.MultipartRequest('POST', _uri(path))
            ..files.add(http.MultipartFile.fromBytes(field, bytes, filename: filename)),
      timeout,
    );
    return result as Json;
  }

  Uri _uri(String path, [Map<String, Object?> query = const {}]) {
    final parameters = {
      for (final MapEntry(:key, :value) in query.entries)
        if (value != null && '$value'.isNotEmpty) key: '$value',
    };
    return _baseUri.replace(
      path: '${_baseUri.path}/api$path',
      queryParameters: parameters.isEmpty ? null : parameters,
    );
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, Object?> query = const {},
    Object? body,
    Duration timeout = defaultTimeout,
  }) => _authorized(() {
    final request = http.Request(method, _uri(path, query));
    if (body != null) {
      request
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body);
    }
    return request;
  }, timeout);

  /// 送出請求；遇到 401 時換發 token 後重試一次。
  Future<Object?> _authorized(http.BaseRequest Function() build, Duration timeout) async {
    final usedToken = _session?.accessToken;
    var response = await _dispatch(build(), usedToken, timeout);
    if (response.statusCode == 401 && usedToken != null) {
      if (!await _renewSession(usedToken)) {
        await clearSession();
        onSessionExpired?.call();
        throw ApiException.sessionExpired;
      }
      response = await _dispatch(build(), _session!.accessToken, timeout);
    }
    return _decode(response);
  }

  Future<http.Response> _dispatch(http.BaseRequest request, String? token, Duration timeout) async {
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    try {
      final streamed = await _http.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw ApiException.timeout;
    } catch (_) {
      // 各平台拋出的型別不同（SocketException、ClientException…），對使用者都是連不上。
      throw ApiException.network;
    }
  }

  /// 多個請求同時遇到 401 時只換發一次。回傳 false 代表必須重新登入；
  /// 換發途中斷線會拋出網路錯誤，不會把使用者登出。
  Future<bool> _renewSession(String expiredToken) {
    return _refreshing ??= () async {
      try {
        // 網頁版的另一個分頁可能已經換發過；先看儲存的內容，避免用掉已失效的 token。
        final stored = await tokens.read();
        if (stored != null && stored.accessToken != expiredToken) {
          _session = stored;
          return true;
        }
        final refreshToken = (stored ?? _session)?.refreshToken;
        if (refreshToken == null) return false;

        final request = http.Request('POST', _uri('/auth/refresh'))
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({'refresh_token': refreshToken});
        final response = await _dispatch(request, null, defaultTimeout);
        if (response.statusCode == 401) return false;
        final data = _decode(response) as Json;
        await setSession(
          StoredSession(
            accessToken: data['access_token'] as String,
            refreshToken: data['refresh_token'] as String?,
            user: _session?.user,
          ),
        );
        return true;
      } finally {
        _refreshing = null;
      }
    }();
  }

  Object? _decode(http.Response response) {
    final status = response.statusCode;
    Object? body;
    if (response.bodyBytes.isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        // 反向代理的錯誤頁是 HTML，不是我們的 JSON。
        if (status < 400) {
          throw ApiException(ApiErrorKind.server, '伺服器回應的內容無法讀取', statusCode: status);
        }
      }
    }
    if (status < 400) return body;

    final fields = body is Json ? body : const <String, dynamic>{};
    final detail = fields['detail'];
    if (status == 503 && detail != null) {
      final message = fields['message'];
      final text = message is String && message.trim().isNotEmpty ? message.trim() : '服務維護中，請稍後再試';
      onMaintenance?.call(text);
      throw ApiException(ApiErrorKind.maintenance, text, statusCode: status);
    }
    throw ApiException(
      switch (status) {
        404 => ApiErrorKind.notFound,
        >= 500 => ApiErrorKind.server,
        _ => ApiErrorKind.rejected,
      },
      detail is String ? detail : '伺服器暫時無法處理，請稍後再試（$status）',
      statusCode: status,
    );
  }

  void dispose() => _http.close();
}
