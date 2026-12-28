import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/vertical_verse.dart';
import 'quote_controller.dart';

/// 每日一句。直排是這個 App 的門面，其他地方不重複使用深色底。
class QuotePanel extends StatelessWidget {
  const QuotePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<QuoteController>();
    final quote = controller.quote;
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(color: colors.panel, borderRadius: Radii.panel),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.x6, Space.x6, Space.x6, Space.x4),
            child: SizedBox(
              height: 216,
              child: AnimatedSwitcher(
                duration: Motion.standard,
                child: Center(
                  key: ValueKey(quote.id),
                  child: VerticalVerse(
                    quote.content,
                    style: context.type.heading.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w400,
                      color: colors.onPanel,
                    ),
                    maxRows: 8,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.x6, 0, Space.x2, Space.x2),
            child: Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: quote.author,
                      style: context.type.captionStrong.copyWith(color: colors.panelGold),
                      children: [
                        TextSpan(
                          text: quote.source,
                          style: context.type.caption.copyWith(color: colors.onPanelMuted),
                        ),
                      ],
                    ),
                  ),
                ),
                if (controller.isAvailable) ...[
                  IconButton(
                    onPressed: () async {
                      try {
                        await controller.toggleFavorite();
                      } catch (error) {
                        if (context.mounted) context.notifyError(error);
                      }
                    },
                    tooltip: quote.isFavorite ? '取消收藏' : '收藏這一句',
                    color: quote.isFavorite ? colors.panelGold : colors.onPanelMuted,
                    icon: Icon(quote.isFavorite ? Icons.bookmark : Icons.bookmark_border),
                  ),
                  IconButton(
                    onPressed: controller.isBusy ? null : controller.showAnother,
                    tooltip: '換一句',
                    color: colors.onPanelMuted,
                    disabledColor: colors.onPanelMuted.withValues(alpha: 0.4),
                    icon: const Icon(Icons.refresh),
                  ),
                ] else
                  const SizedBox(height: minTapTarget),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
