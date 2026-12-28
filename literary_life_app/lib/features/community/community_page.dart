import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/states.dart';
import '../../models/work.dart';
import '../friends/friends_page.dart';
import '../groups/groups_page.dart';
import 'feed_controller.dart';
import 'work_tile.dart';

class CommunityPage extends StatelessWidget {
  const CommunityPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FeedController>();
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return PagedView<LiteraryWork>(
      controller: controller,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: '社群',
            actions: [
              IconButton(
                onPressed: () => open(const GroupsPage()),
                tooltip: '群組',
                icon: const Icon(Icons.groups_outlined),
              ),
              IconButton(
                onPressed: () => open(const FriendsPage()),
                tooltip: '好友',
                icon: const Icon(Icons.person_add_alt_outlined),
              ),
            ],
          ),
          SegmentedButton<WorkType>(
            segments: [
              for (final type in WorkType.values)
                ButtonSegment(value: type, label: Text(type.label)),
            ],
            selected: {controller.type},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => controller.selectType(selection.first),
          ),
          const SizedBox(height: Space.x2),
        ],
      ),
      empty: controller.type == WorkType.life
          ? const Notice(title: '還沒有人分享生活', message: '寫作時把分類設為「生活」，發布後就會出現在這裡')
          : const Notice(title: '還沒有發布的作品', message: '第一篇，也許就是你的'),
      itemBuilder: (context, work, _) => WorkTile(work),
    );
  }
}
