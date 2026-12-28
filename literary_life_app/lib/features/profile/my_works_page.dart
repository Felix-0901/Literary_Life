import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/states.dart';
import '../../models/work.dart';
import '../community/article_page.dart';
import '../community/share_sheet.dart';
import '../writing/editor_page.dart';
import 'my_works_controller.dart';

class MyWorksPage extends StatelessWidget {
  const MyWorksPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MyWorksController>();
    return Scaffold(
      appBar: AppBar(title: const Text('我的作品')),
      body: PagedView<LiteraryWork>(
        controller: controller,
        header: Padding(
          padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x2),
          child: SegmentedButton<WorkFilter>(
            segments: [
              for (final filter in WorkFilter.values)
                ButtonSegment(value: filter, label: Text(filter.label)),
            ],
            selected: {controller.filter},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => controller.selectFilter(selection.first),
          ),
        ),
        empty: switch (controller.filter) {
          WorkFilter.published => const Notice(title: '還沒有發布的作品', message: '寫好的草稿可以隨時發布到社群'),
          WorkFilter.drafts => const Notice(title: '沒有草稿', message: '寫到一半的作品會留在這裡'),
          WorkFilter.all => Notice(
            title: '還沒有作品',
            message: '不必等到想清楚才開始寫',
            actionLabel: '開始寫作',
            onAction: () => openEditor(context),
          ),
        },
        itemBuilder: (context, work, _) => _OwnWorkTile(work),
      ),
    );
  }
}

class _OwnWorkTile extends StatelessWidget {
  const _OwnWorkTile(this.work);

  final LiteraryWork work;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => openEditor(context, work: work),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [work.isPublished ? '已發布' : '草稿', work.genre].join('・'),
                  style: context.type.kicker.copyWith(
                    color: work.isPublished ? null : context.colors.inkFaint,
                  ),
                ),
                const SizedBox(height: Space.x1),
                Text(
                  work.title,
                  style: context.type.heading,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: Space.x1),
                Text(
                  work.excerpt,
                  style: context.type.excerpt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: Space.x2),
                Text(
                  [
                    '${formatRelative(work.updatedAt)}更新',
                    '${countCharacters(work.content)} 字',
                    if (work.responseCount > 0) '${work.responseCount} 則回應',
                  ].join('・'),
                  style: context.type.caption,
                ),
              ],
            ),
          ),
          FlushRight(
            dy: -Space.x3,
            child: PopupMenuButton<VoidCallback>(
              tooltip: '更多',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(value: () => openArticle(context, work), child: const Text('閱讀與回應')),
                PopupMenuItem(
                  value: () => showShareSheet(context, work),
                  child: const Text('分享給好友或群組'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
