import 'package:flutter/foundation.dart';

/// 後端網址。正式建置時以 `--dart-define=API_BASE_URL=https://…` 指定。
abstract final class ApiConfig {
  static const _override = String.fromEnvironment('API_BASE_URL');

  static Uri get baseUri {
    if (_override.isNotEmpty) return Uri.parse(_override);
    // Android 模擬器以 10.0.2.2 連到開發機本身。
    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : 'localhost';
    return Uri.parse('http://$host:8000');
  }
}
