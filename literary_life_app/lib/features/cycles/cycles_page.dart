import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/ai_repository.dart';
import '../../models/records.dart';
import '../../models/work.dart';
import 'cycle_controller.dart';
import 'cycle_progress.dart';
import 'start_cycle_sheet.dart';

class CyclesPage extends StatefulWidget {
  const CyclesPage({super.key});

  @override
  State<CyclesPage> createState() => _CyclesPageState();
}

class _CyclesPageState extends State<CyclesPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<CycleController>().load();
    });
  }

  Future<void> _end(WritingCycle cycle) async {
    final confirmed = await confirm(
      context,
      title: '提前結束這個週期？',
      message: '結束後就能整理期間內的靈感，但無法重新開啟。',
      confirmLabel: '結束週期',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<CycleController>().end(cycle);
    } catch (error) {
      if (mounted) context.notifyError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CycleController>();
    final active = controller.active;
    return Scaffold(
      appBar: AppBar(title: const Text('創作週期')),
      body: RefreshIndicator(
        onRefresh: controller.load,
        child: ContentFrame(
          builder: (context, padding) {
            if (!controller.hasLoaded) {
              final error = controller.error;
              return error == null
                  ? const LoadingIndicatorBox()
                  : Notice.error(message: error, onRetry: controller.load);
            }
            return ListView(
              padding: padding.copyWith(top: Space.x4, bottom: Space.x8),
              children: [
                if (active != null) ...[
                  CycleProgress(active),
                  const SizedBox(height: Space.x3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          formatRange(active.startDate, active.endDate),
                          style: context.type.caption,
                        ),
                      ),
                      QuietLink('提前結束', onPressed: () => _end(active)),
                    ],
                  ),
                ] else
                  FilledButton(
                    onPressed: () => showStartCycleSheet(context),
                    child: const Text('開始一個創作週期'),
                  ),
                const SizedBox(height: Space.x6),
                const SectionHeader('過去的週期'),
                const Divider(),
                if (controller.completed.isEmpty)
                  const Notice(title: '還沒有完成的週期', message: '完成一個週期後，可以在這裡整理期間內的靈感'),
                for (final cycle in controller.completed) ...[
                  _CompletedCycle(cycle),
                  const Divider(),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CompletedCycle extends StatelessWidget {
  const _CompletedCycle(this.cycle);

  final WritingCycle cycle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.x2),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${cycle.days} 天', style: context.type.section),
              Text(formatRange(cycle.startDate, cycle.endDate), style: context.type.caption),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: () => showAppSheet<void>(context, builder: (_) => _AnalysisSheet(cycle)),
          child: const Text('整理靈感'),
        ),
      ],
    ),
  );
}

/// AI 從週期內的靈感歸納主題與題目。
class _AnalysisSheet extends StatefulWidget {
  const _AnalysisSheet(this.cycle);

  final WritingCycle cycle;

  @override
  State<_AnalysisSheet> createState() => _AnalysisSheetState();
}

class _AnalysisSheetState extends State<_AnalysisSheet> {
  late Future<CycleAnalysis> _analysis = _load();

  Future<CycleAnalysis> _load() => context.read<AiRepository>().analyzeCycle(widget.cycle.id);

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '${formatRange(widget.cycle.startDate, widget.cycle.endDate)} 的靈感',
    child: FutureBuilder(
      future: _analysis,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Column(
            children: [
              const LoadingIndicatorBox(),
              Text('正在讀你這段時間的靈感', style: context.type.caption),
              const SizedBox(height: Space.x8),
            ],
          );
        }
        final error = snapshot.error;
        if (error != null) {
          // 沒有靈感不是故障，不需要「再試一次」。
          return error is ApiException && error.kind == ApiErrorKind.notFound
              ? const Notice(title: '這段期間沒有靈感', message: '在週期內記下的靈感，才會出現在這裡')
              : Notice.error(
                  message: ApiException.describe(error),
                  onRetry: () => setState(() => _analysis = _load()),
                );
        }
        return _AnalysisView(snapshot.requireData);
      },
    ),
  );
}

class _AnalysisView extends StatelessWidget {
  const _AnalysisView(this.analysis);

  final CycleAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final sections = [
      ('反覆出現的主題', analysis.themes.join('、')),
      ('關鍵字', analysis.keywords.join('、')),
      ('情緒', analysis.emotions.join('、')),
      ('適合的文體', analysis.recommendedGenre),
      ('題目', analysis.titles.join('\n')),
      ('開頭', analysis.openings.join('\n')),
    ].where((section) => section.$2.isNotEmpty);
    if (sections.isEmpty) return SelectableText(analysis.text, style: context.type.body);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, text) in sections)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.type.kicker),
                  const SizedBox(height: Space.x1),
                  Text(text, style: context.type.section.copyWith(fontWeight: FontWeight.w400)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
