import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/sheet.dart';
import '../../models/records.dart';
import '../cycles/cycle_controller.dart';
import 'inspiration_controller.dart';

/// 新增或編輯靈感。[prefill] 用於語音轉錄後，讓使用者先確認再儲存。
Future<void> showInspirationSheet(
  BuildContext context, {
  Inspiration? inspiration,
  InspirationDraft? prefill,
}) => showAppSheet<void>(
  context,
  builder: (_) => _InspirationSheet(inspiration: inspiration, prefill: prefill),
);

class _InspirationSheet extends StatefulWidget {
  const _InspirationSheet({this.inspiration, this.prefill});

  final Inspiration? inspiration;
  final InspirationDraft? prefill;

  @override
  State<_InspirationSheet> createState() => _InspirationSheetState();
}

class _InspirationSheetState extends State<_InspirationSheet> {
  late final _existing = widget.inspiration;
  late final _subject = TextEditingController(
    text: _existing?.objectOrEvent ?? widget.prefill?.objectOrEvent,
  );
  late final _detail = TextEditingController(
    text: _existing?.detailText ?? widget.prefill?.detailText,
  );
  late final _feeling = TextEditingController(text: _existing?.feeling);
  late final _location = TextEditingController(text: _existing?.location);
  late final _keywords = TextEditingController(text: _existing?.keywords);
  late DateTime _time = _existing?.eventTime ?? widget.prefill?.eventTime ?? DateTime.now();
  late final _initial = _snapshot();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initial;
  }

  @override
  void dispose() {
    for (final controller in [_subject, _detail, _feeling, _location, _keywords]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _snapshot() => [
    _subject.text,
    _detail.text,
    _feeling.text,
    _location.text,
    _keywords.text,
    _time.toIso8601String(),
  ].join('\u0000');

  /// 語音轉錄的內容尚未儲存，直接關閉就會消失，因此一律視為有變更。
  bool get _hasUnsavedInput => widget.prefill != null || _snapshot() != _initial;

  Future<void> _close() async {
    final leave =
        !_hasUnsavedInput ||
        await confirm(
          context,
          title: '捨棄這些內容？',
          message: '剛才輸入的文字還沒有儲存。',
          confirmLabel: '捨棄',
          destructive: true,
        );
    if (leave && mounted) Navigator.pop(context);
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _time,
      firstDate: DateTime(1970),
      lastDate: now.isAfter(_time) ? now : _time,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_time));
    if (!mounted) return;
    setState(() {
      _time = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _time.hour,
        time?.minute ?? _time.minute,
      );
    });
  }

  Future<void> _save() async {
    final draft = InspirationDraft(
      eventTime: _time,
      objectOrEvent: _subject.text.trim(),
      detailText: _detail.text.trim(),
      feeling: _feeling.text.trim(),
      location: _location.text.trim(),
      keywords: _keywords.text.trim(),
    );
    if (draft.objectOrEvent.isEmpty && draft.detailText.isEmpty) {
      setState(() => _error = '寫下發生了什麼，或至少一點細節');
      return;
    }
    final controller = context.read<InspirationController>();
    final cycleId = context.read<CycleController>().active?.id;
    await _run(() async {
      final existing = _existing;
      if (existing == null) {
        await controller.create(draft, cycleId: cycleId);
      } else {
        await controller.update(existing.id, draft);
      }
    }, done: _existing == null ? '靈感已記下' : '靈感已更新');
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: '刪除這筆靈感？',
      message: '刪除後無法復原，已經寫成的作品不受影響。',
      confirmLabel: '刪除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final controller = context.read<InspirationController>();
    await _run(() => controller.delete(_existing!.id), done: '靈感已刪除');
  }

  Future<void> _run(Future<void> Function() action, {required String done}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      final host = Navigator.of(context).context;
      Navigator.pop(context);
      if (host.mounted) host.notify(done);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ApiException.describe(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
      TextEditingController controller,
      String label,
      String hint, {
      int minLines = 1,
      int maxLines = 1,
      bool autofocus = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x4),
      child: TextField(
        controller: controller,
        minLines: minLines,
        maxLines: maxLines,
        autofocus: autofocus,
        textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _close();
      },
      child: SheetFrame(
        title: _existing == null ? '記一筆靈感' : '編輯靈感',
        footer: Row(
          children: [
            if (_existing != null) ...[
              OutlinedButton(
                onPressed: _busy ? null : _delete,
                style: OutlinedButton.styleFrom(foregroundColor: context.colors.seal),
                child: const Text('刪除'),
              ),
              const SizedBox(width: Space.x3),
            ],
            Expanded(
              child: SubmitButton(label: '儲存', busy: _busy, onPressed: _save),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: Space.x2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FormError(_error),
              field(
                _subject,
                '事件或物品',
                '發生了什麼？看見了什麼？',
                autofocus: _existing == null && widget.prefill == null,
              ),
              field(_detail, '細節', '光線、聲音、氣味、對話', minLines: 3, maxLines: 8),
              field(_feeling, '當下的感受', '安靜、想念、有點好笑'),
              field(_location, '地點', '在哪裡？'),
              field(_keywords, '關鍵字', '以空白或頓號分隔'),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule, size: 20),
                label: Text(formatDateTime(_time)),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  backgroundColor: context.colors.surface,
                  foregroundColor: context.colors.ink,
                  textStyle: context.type.body,
                  padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
