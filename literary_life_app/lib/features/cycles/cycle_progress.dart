import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../models/records.dart';

String describeRemaining(WritingCycle cycle, DateTime now) {
  final remaining = cycle.daysRemaining(now);
  return remaining == 0 ? '今天是最後一天' : '還有 $remaining 天';
}

/// 週期進度。兩週以內一天一格，更長的週期改用連續的線。
class CycleProgress extends StatelessWidget {
  const CycleProgress(this.cycle, {this.now, super.key});

  final WritingCycle cycle;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final moment = now ?? DateTime.now();
    final elapsed = cycle.daysElapsed(moment);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: Text('${cycle.days} 天創作週期', style: context.type.section)),
            Text(describeRemaining(cycle, moment), style: context.type.captionStrong),
          ],
        ),
        const SizedBox(height: Space.x3),
        ExcludeSemantics(
          child: SizedBox(
            height: 4,
            child: cycle.days <= 14
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var day = 0; day < cycle.days; day++) ...[
                        if (day > 0) const SizedBox(width: Space.x1),
                        Expanded(
                          child: ColoredBox(
                            color: day < elapsed
                                ? context.colors.gold
                                // 今天這一格先上淡色，第一天才不會看起來像沒有開始。
                                : day == elapsed
                                ? context.colors.gold.withValues(alpha: 0.4)
                                : context.colors.rule,
                          ),
                        ),
                      ],
                    ],
                  )
                : LinearProgressIndicator(value: elapsed / cycle.days, minHeight: 4),
          ),
        ),
      ],
    );
  }
}
