import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/sheet.dart';
import 'cycle_controller.dart';

Future<void> showStartCycleSheet(BuildContext context) =>
    showAppSheet<void>(context, builder: (_) => const _StartCycleSheet());

class _StartCycleSheet extends StatefulWidget {
  const _StartCycleSheet();

  @override
  State<_StartCycleSheet> createState() => _StartCycleSheetState();
}

class _StartCycleSheetState extends State<_StartCycleSheet> {
  static const _min = 1;
  static const _max = 365;
  static const _presets = [3, 7, 14, 30];

  int _days = 7;
  bool _busy = false;
  String? _error;

  void _change(int days) => setState(() => _days = days.clamp(_min, _max));

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<CycleController>().start(_days);
      if (!mounted) return;
      final host = Navigator.of(context).context;
      Navigator.pop(context);
      if (host.mounted) host.notify('$_days 天的創作週期開始了');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ApiException.describe(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '開始一個創作週期',
    footer: SubmitButton(label: '開始', busy: _busy, onPressed: _start),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormError(_error),
        Text('這段期間記下的靈感會歸在同一個週期，結束後可以整理成作品。', style: context.type.bodyMuted),
        const SizedBox(height: Space.x6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              onPressed: _days > _min ? () => _change(_days - 1) : null,
              tooltip: '少一天',
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 136,
              child: Text('$_days 天', textAlign: TextAlign.center, style: context.type.display),
            ),
            IconButton.outlined(
              onPressed: _days < _max ? () => _change(_days + 1) : null,
              tooltip: '多一天',
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: Space.x5),
        Row(
          children: [
            for (final days in _presets) ...[
              if (days != _presets.first) const SizedBox(width: Space.x2),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _change(days),
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: days == _days ? context.colors.wash : null,
                  ),
                  child: Text('$days 天'),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}
