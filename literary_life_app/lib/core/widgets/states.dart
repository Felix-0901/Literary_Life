import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// 沒有內容或發生錯誤時的說明。金色短豎線是全站共用的記號，取代各頁不同的圖示。
class Notice extends StatelessWidget {
  const Notice({required this.title, this.message, this.actionLabel, this.onAction, super.key});

  const Notice.error({required String message, required VoidCallback onRetry, Key? key})
    : this(title: '沒有載入成功', message: message, actionLabel: '再試一次', onAction: onRetry, key: key);

  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.x6, vertical: Space.x10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 2, height: Space.x8, color: context.colors.gold),
            const SizedBox(height: Space.x4),
            Text(title, style: context.type.section, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Space.x2),
              Text(message!, style: context.type.caption, textAlign: TextAlign.center),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: Space.x5),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    ),
  );
}

class LoadingIndicatorBox extends StatelessWidget {
  const LoadingIndicatorBox({this.label = '載入中', super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Space.x8),
      child: SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: label),
      ),
    ),
  );
}

/// 清單第一次載入時的佔位：形狀與真正的項目接近，載入完成時畫面不會跳動。
class ListPlaceholder extends StatelessWidget {
  const ListPlaceholder({this.count = 4, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: context.colors.wash,
          borderRadius: const BorderRadius.all(Radius.circular(3)),
        ),
      ),
    );
    return Semantics(
      label: '載入中',
      child: ExcludeSemantics(
        child: Column(
          children: [
            for (var index = 0; index < count; index++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.x6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(index.isEven ? 0.5 : 0.38, 20),
                    const SizedBox(height: Space.x3),
                    bar(1, 12),
                    const SizedBox(height: Space.x2),
                    bar(0.72, 12),
                  ],
                ),
              ),
              if (index < count - 1) const Divider(),
            ],
          ],
        ),
      ),
    );
  }
}
