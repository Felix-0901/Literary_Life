import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// 依可用寬度算出左右留白，讓內容置中且不超過 [maxWidth]。
///
/// 以留白實作而不是把整個清單縮窄，寬螢幕上滑鼠停在兩側空白處也能捲動。
class ContentFrame extends StatelessWidget {
  const ContentFrame({required this.builder, this.maxWidth = Measure.list, this.gutter, super.key});

  final double maxWidth;
  final double? gutter;
  final Widget Function(BuildContext context, EdgeInsets padding) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = math.max(gutter ?? Space.gutter(context), (constraints.maxWidth - maxWidth) / 2);
      return builder(context, EdgeInsets.symmetric(horizontal: side));
    },
  );
}

/// 主要分頁的刊頭：左側大標題、右側操作，與內容共用同一條左邊線。
class PageHeader extends StatelessWidget {
  const PageHeader({required this.title, this.kicker, this.actions = const [], super.key});

  final String title;
  final String? kicker;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: MediaQuery.sizeOf(context).width >= Breakpoints.wide ? Space.x8 : Space.x3,
      bottom: Space.x2,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kicker != null) Text(kicker!, style: context.type.caption),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minTapTarget),
          child: Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(title, style: context.type.title)),
              ),
              FlushRight(
                child: Row(mainAxisSize: MainAxisSize.min, children: actions),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// 圖示按鈕的觸控範圍比圖示大；往右推回這段差距，圖示才會貼齊內容的右側邊線。
class FlushRight extends StatelessWidget {
  const FlushRight({required this.child, this.dy = 0, super.key});

  final Widget child;
  final double dy;

  @override
  Widget build(BuildContext context) =>
      Transform.translate(offset: Offset((minTapTarget - 22) / 2, dy), child: child);
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {this.action, super.key});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: minTapTarget),
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(title, style: context.type.section)),
        ),
        ?action,
      ],
    ),
  );
}

/// 標題列右側或區塊標題旁的文字連結；文字右緣與內容對齊。
class QuietLink extends StatelessWidget {
  const QuietLink(this.label, {required this.onPressed, super.key});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.only(left: Space.x4),
      textStyle: context.type.captionStrong,
    ),
    child: Text(label),
  );
}

/// 暱稱的第一個字，做成方形印章。
class Seal extends StatelessWidget {
  const Seal(this.character, {this.size = 40, this.filled = false, super.key});

  final String character;
  final double size;

  /// 墨色底、紙色字，用於品牌標誌與自己的頭像。
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: filled ? colors.panel : colors.wash,
            borderRadius: BorderRadius.circular(size * 0.12),
            border: Border.all(color: filled ? colors.panel : colors.rule),
          ),
          child: Center(
            child: MediaQuery.withNoTextScaling(
              child: Text(
                character,
                style: context.type.heading.copyWith(
                  fontSize: size * 0.46,
                  height: 1,
                  color: filled ? colors.onPanel : colors.inkMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 圖示加上一小段文字的附註，例如地點、感受。
class InlineNote extends StatelessWidget {
  const InlineNote(this.icon, this.text, {super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: context.colors.inkFaint),
      const SizedBox(width: Space.x1),
      Flexible(
        child: Text(
          text,
          style: context.type.caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}
