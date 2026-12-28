import 'package:material_ui/material_ui.dart';

/// 直排、由右至左的短句，用於每日一句與登入頁。
///
/// 依傳統詩文的排法，以標點斷句換行並省略標點；螢幕閱讀器仍會讀到完整原文。
class VerticalVerse extends StatelessWidget {
  const VerticalVerse(this.text, {required this.style, this.maxRows = 9, super.key});

  final String text;
  final TextStyle style;

  /// 一直行最多幾個字，較長的句子會接到下一行。
  final int maxRows;

  static final _breaks = RegExp(r'[，。？！；：、,.?!;:\s「」『』《》〈〉]+');

  static List<String> columnsOf(String text, int maxRows) {
    final columns = <String>[];
    for (final clause in text.split(_breaks)) {
      final characters = clause.characters.toList();
      if (characters.isEmpty) continue;
      // 長句平均分配，避免最後一行只剩一個字。
      final parts = (characters.length / maxRows).ceil();
      final size = (characters.length / parts).ceil();
      for (var start = 0; start < characters.length; start += size) {
        columns.add(characters.skip(start).take(size).join());
      }
    }
    return columns;
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = style.fontSize ?? 20;
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            textDirection: TextDirection.rtl,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, column) in columnsOf(text, maxRows).indexed) ...[
                if (index > 0) SizedBox(width: fontSize * 0.8),
                Text(
                  column.characters.join('\n'),
                  textAlign: TextAlign.center,
                  style: style.copyWith(height: 1.35),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
