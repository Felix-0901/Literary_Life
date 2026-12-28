import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/sheet.dart';
import '../../data/ai_repository.dart';
import '../../models/records.dart';
import 'inspiration_sheet.dart';
import 'voice_recorder.dart';

/// 錄音、轉成文字，再交給靈感表單讓使用者確認。
Future<void> showVoiceSheet(BuildContext context, {VoiceRecorder? recorder}) async {
  final startedAt = DateTime.now();
  final result = await showAppSheet<({String title, String transcript})>(
    context,
    dismissible: false,
    builder: (_) => VoiceSheet(recorder: recorder ?? DeviceVoiceRecorder()),
  );
  if (result == null || !context.mounted) return;
  await showInspirationSheet(
    context,
    prefill: InspirationDraft(
      eventTime: startedAt,
      objectOrEvent: result.title,
      detailText: result.transcript,
    ),
  );
}

enum _Stage { idle, recording, recorded, transcribing }

class VoiceSheet extends StatefulWidget {
  const VoiceSheet({required this.recorder, super.key});

  final VoiceRecorder recorder;

  /// 與後端 MAX_AUDIO_SECONDS 的預設值一致。
  static const maxDuration = Duration(minutes: 5);

  @override
  State<VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<VoiceSheet> {
  late final StreamSubscription<bool> _playingSubscription;
  _Stage _stage = _Stage.idle;
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  bool _playing = false;
  bool _switching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _playingSubscription = widget.recorder.playing.listen((playing) {
      if (mounted) setState(() => _playing = playing);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _playingSubscription.cancel();
    widget.recorder.dispose();
    super.dispose();
  }

  /// 開始與停止都需要一點時間；期間忽略重複點擊。
  Future<void> _guard(Future<void> Function() action, String failure) async {
    if (_switching) return;
    _switching = true;
    try {
      await action();
    } on MicrophoneDenied {
      if (mounted) setState(() => _error = '沒有麥克風權限，請到系統設定開啟後再試');
    } catch (_) {
      if (mounted) setState(() => _error = failure);
    } finally {
      _switching = false;
    }
  }

  Future<void> _start() => _guard(() async {
    await widget.recorder.start();
    if (!mounted) return;
    setState(() {
      _stage = _Stage.recording;
      _elapsed = Duration.zero;
      _error = null;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _elapsed += const Duration(seconds: 1));
      if (_elapsed >= VoiceSheet.maxDuration) _stop();
    });
  }, '無法開始錄音，請確認麥克風沒有被其他程式占用');

  Future<void> _stop() {
    _timer?.cancel();
    return _guard(() async {
      await widget.recorder.stop();
      if (mounted) setState(() => _stage = _Stage.recorded);
    }, '錄音沒有成功儲存，請再錄一次');
  }

  Future<void> _transcribe() async {
    final repository = context.read<AiRepository>();
    setState(() {
      _stage = _Stage.transcribing;
      _error = null;
    });
    try {
      final recording = await widget.recorder.read();
      final result = await repository.transcribe(recording.bytes, recording.filename);
      if (mounted) Navigator.pop(context, result);
    } catch (error) {
      if (!mounted) return;
      // 錄音還在，可以直接再試一次，不必重錄。
      setState(() {
        _stage = _Stage.recorded;
        _error = ApiException.describe(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '用說的',
    closable: _stage != _Stage.transcribing,
    footer: _stage == _Stage.recorded
        ? Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: _start, child: const Text('重錄')),
              ),
              const SizedBox(width: Space.x3),
              Expanded(
                child: FilledButton(onPressed: _transcribe, child: const Text('轉成文字')),
              ),
            ],
          )
        : null,
    child: Column(
      children: [
        FormError(_error),
        SizedBox(
          height: 208,
          child: AnimatedSwitcher(
            duration: Motion.standard,
            child: KeyedSubtree(key: ValueKey(_stage), child: _body(context)),
          ),
        ),
      ],
    ),
  );

  Widget _body(BuildContext context) {
    final clock = Text(
      formatDuration(_elapsed),
      style: context.type.display.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: switch (_stage) {
          _Stage.idle => [
            _RoundButton(icon: Icons.mic, label: '開始錄音', onPressed: _start),
            const SizedBox(height: Space.x5),
            Text(
              '最長 ${VoiceSheet.maxDuration.inMinutes} 分鐘。\n錄音只用來轉成文字，不會保存。',
              style: context.type.caption,
              textAlign: TextAlign.center,
            ),
          ],
          _Stage.recording => [
            clock,
            const SizedBox(height: Space.x5),
            _RoundButton(icon: Icons.stop, label: '停止錄音', onPressed: _stop, active: true),
          ],
          _Stage.recorded => [
            clock,
            const SizedBox(height: Space.x5),
            _RoundButton(
              icon: _playing ? Icons.pause : Icons.play_arrow,
              label: _playing ? '暫停' : '試聽',
              onPressed: () => _guard(widget.recorder.playOrPause, '無法播放這段錄音'),
              quiet: true,
            ),
          ],
          _Stage.transcribing => [
            const SizedBox.square(
              dimension: 32,
              child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: '正在轉成文字'),
            ),
            const SizedBox(height: Space.x5),
            Text('正在轉成文字', style: context.type.section),
            const SizedBox(height: Space.x1),
            Text('時間與錄音長度相近，請稍候', style: context.type.caption),
          ],
        },
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.quiet = false,
  });

  static const double _size = 80;

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool active;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: label,
      // 按鈕比一般圖示大，提示要移到按鈕外面。
      verticalOffset: _size / 2 + Space.x2,
      child: SizedBox.square(
        dimension: _size,
        child: IconButton(
          onPressed: onPressed,
          iconSize: 36,
          style: IconButton.styleFrom(
            backgroundColor: quiet ? colors.wash : (active ? colors.seal : null),
            foregroundColor: quiet ? colors.ink : (active ? colors.paper : null),
          ).merge(quiet || active ? null : _filled(context)),
          icon: Icon(icon),
        ),
      ),
    );
  }

  ButtonStyle _filled(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton.styleFrom(backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary);
  }
}
