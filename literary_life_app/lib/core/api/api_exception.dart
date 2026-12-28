enum ApiErrorKind { network, timeout, sessionExpired, maintenance, notFound, rejected, server }

/// 所有網路錯誤的統一型別；[message] 可以直接顯示給使用者。
class ApiException implements Exception {
  const ApiException(this.kind, this.message, {this.statusCode});

  final ApiErrorKind kind;
  final String message;
  final int? statusCode;

  static const network = ApiException(ApiErrorKind.network, '連不上網路，請檢查連線後再試一次');
  static const timeout = ApiException(ApiErrorKind.timeout, '等候時間過長，請稍後再試');
  static const sessionExpired = ApiException(ApiErrorKind.sessionExpired, '登入已逾時，請重新登入');

  /// 把任何例外轉成可以顯示的文字，不讓型別名稱或堆疊出現在畫面上。
  static String describe(Object error) => error is ApiException ? error.message : '發生未預期的錯誤，請稍後再試';

  @override
  String toString() => message;
}
