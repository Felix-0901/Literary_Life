import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/frame.dart';
import '../../models/records.dart';

/// 日記式的一列：左欄是日期，右欄是內容。同一天的第二筆起不重複日期。
class InspirationTile extends StatelessWidget {
  const InspirationTile(this.inspiration, {required this.showDate, this.onTap, super.key});

  final Inspiration inspiration;
  final bool showDate;
  final VoidCallback? onTap;

  static const dateColumnWidth = 52.0;

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final time = inspiration.eventTime;
    final detail = inspiration.detailText;
    final notes = [
      if (inspiration.location.isNotEmpty) (Icons.place_outlined, inspiration.location),
      if (inspiration.feeling.isNotEmpty) (Icons.favorite_border, inspiration.feeling),
      for (final word in inspiration.keywordList) (Icons.tag, word),
    ];
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.x4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: dateColumnWidth,
              child: showDate
                  ? MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${time.day}', style: context.type.title.copyWith(height: 1.1)),
                          Text('${time.month} 月', style: context.type.caption),
                        ],
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    inspiration.headline,
                    style: context.type.section,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (detail.isNotEmpty && detail != inspiration.headline) ...[
                    const SizedBox(height: Space.x1),
                    Text(
                      detail,
                      style: context.type.excerpt,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: Space.x2),
                    Wrap(
                      spacing: Space.x4,
                      runSpacing: Space.x1,
                      children: [for (final (icon, text) in notes) InlineNote(icon, text)],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
