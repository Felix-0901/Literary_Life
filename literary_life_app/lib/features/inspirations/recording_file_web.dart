import 'dart:typed_data';

/// 網頁錄音時不使用路徑，但 record 套件要求傳入。
Future<String> recordingPath(String extension) async => 'voice.$extension';

Future<Uint8List> readRecording(String path) => throw UnsupportedError('網頁以 blob 網址讀取錄音');

Future<void> deleteRecording(String path) async {}
