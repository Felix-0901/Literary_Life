import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String> recordingPath(String extension) async {
  final directory = await getTemporaryDirectory();
  return '${directory.path}/voice_${DateTime.now().millisecondsSinceEpoch}.$extension';
}

Future<Uint8List> readRecording(String path) => File(path).readAsBytes();

Future<void> deleteRecording(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // 系統可能已經清掉暫存目錄。
  }
}
