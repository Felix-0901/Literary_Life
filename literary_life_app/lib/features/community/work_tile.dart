import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../models/work.dart';
import 'article_page.dart';
import 'bookmark_controller.dart';

/// 目錄式的一則作品：文體、標題、摘要、作者與時間。
class WorkTile extends StatelessWidget {
  const WorkTile(this.work, {super.key});

  final LiteraryWork work;

  @override
  Widget build(BuildContext context) {
    final sharer = work.sharedByNickname;
    final sharedByOther = sharer != null && sharer != work.authorNickname;
    return InkWell(
      onTap: () => openArticle(context, work),
      child: Padding(
        padding: const EdgeInsets.only(top: Space.x5, bottom: Space.x2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                work.genre,
                if (sharedByOther) '$sharer 分享',
                if (!work.isPublished) '僅分享給你',
              ].join('・'),
              style: context.type.kicker,
            ),
            const SizedBox(height: Space.x1),
            Text(
              work.title,
              style: context.type.heading,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: Space.x2),
            Text(
              work.excerpt,
              style: context.type.excerpt,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      work.authorNickname,
                      formatRelative(work.createdAt),
                      if (work.responseCount > 0) '${work.responseCount} 則回應',
                    ].join('・'),
                    style: context.type.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FlushRight(child: BookmarkButton(work)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class BookmarkButton extends StatelessWidget {
  const BookmarkButton(this.work, {super.key});

  final LiteraryWork work;

  @override
  Widget build(BuildContext context) {
    final bookmarked = context.select<BookmarkController, bool>(
      (controller) => controller.isBookmarked(work),
    );
    return IconButton(
      onPressed: () async {
        try {
          await context.read<BookmarkController>().toggle(work);
        } catch (error) {
          if (context.mounted) context.notifyError(error);
        }
      },
      isSelected: bookmarked,
      tooltip: bookmarked ? '取消收藏' : '收藏',
      color: bookmarked ? context.colors.goldInk : context.colors.inkFaint,
      icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border),
    );
  }
}
