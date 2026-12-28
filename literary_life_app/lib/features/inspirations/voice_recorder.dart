import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

import 'recording_file.dart';

class MicrophoneDenied implements Exception {
  const MicrophoneDenied();
}

/// 錄音與試聽。抽成介面，讓畫面的流程可以在沒有麥克風的環境測試。
abstract interface class VoiceRecorder {
  Future<void> start();
  Future<void> stop();
  Future<void> playOrPause();
  Stream<bool> get playing;

  /// 錄音內容與檔名；後端以副檔名辨識格式。
  Future<({Uint8List bytes, String filename})> read();
  Future<void> discard();
  Future<void> dispose();
}

class DeviceVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  String _extension = 'm4a';

  /// 手機與桌面是檔案路徑，網頁是 `blob:` 網址。
  String? _location;

  @override
  Future<void> start() async {
    if (!await _recorder.hasPermission()) throw const MicrophoneDenied();
    await discard();
    // Chrome、Firefox 只能錄 WebM/Opus，舊版 Safari 只能錄 MP4/AAC。
    final useOpus = kIsWeb && await _recorder.isEncoderSupported(AudioEncoder.opus);
    _extension = useOpus ? 'webm' : 'm4a';
    await _recorder.start(
      RecordConfig(
        encoder: useOpus ? AudioEncoder.opus : AudioEncoder.aacLc,
        // 人聲單聲道 64 kbps 已足夠辨識；五分鐘約 2.4 MB。
        bitRate: 64000,
        numChannels: 1,
      ),
      path: await recordingPath(_extension),
    );
  }

  @override
  Future<void> stop() async => _location = await _recorder.stop();

  @override
  Stream<bool> get playing => _player.playerStateStream.map(
    (state) => state.playing && state.processingState != ProcessingState.completed,
  );

  @override
  Future<void> playOrPause() async {
    final location = _location;
    if (location == null) return;
    if (_player.playing && _player.processingState != ProcessingState.completed) {
      return _player.pause();
    }
    if (_player.audioSource == null) {
      kIsWeb ? await _player.setUrl(location) : await _player.setFilePath(location);
    } else if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    // play() 在播放結束時才完成，不等待它。
    _player.play().ignore();
  }

  @override
  Future<({Uint8List bytes, String filename})> read() async {
    await _player.stop();
    final location = _location!;
    final bytes = kIsWeb
        ? (await http.get(Uri.parse(location))).bodyBytes
        : await readRecording(location);
    return (bytes: bytes, filename: 'voice.$_extension');
  }

  @override
  Future<void> discard() async {
    final location = _location;
    _location = null;
    await _player.stop();
    await _player.clearAudioSources();
    if (location != null && !kIsWeb) await deleteRecording(location);
  }

  @override
  Future<void> dispose() async {
    await _recorder.dispose();
    await discard();
    await _player.dispose();
  }
}
