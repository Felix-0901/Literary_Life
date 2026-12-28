import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/sheet.dart';
import '../../data/auth_repository.dart';
import '../../models/user.dart';
import '../auth/auth_controller.dart';
import '../community/bookmark_controller.dart';
import '../cycles/cycles_page.dart';
import '../inspirations/inspiration_controller.dart';
import 'account_sheets.dart';
import 'bookmarks_page.dart';
import 'my_works_controller.dart';
import 'my_works_page.dart';
import 'settings_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  ProfileStats? _stats;
  late final Listenable _sources;

  @override
  void initState() {
    super.initState();
    // 作品、靈感或收藏有變動時，數字跟著更新。
    _sources = Listenable.merge([
      context.read<MyWorksController>(),
      context.read<InspirationController>(),
      context.read<BookmarkController>(),
    ]);
    _load();
  }

  Future<void> _load() async {
    try {
      final stats = await context.read<AuthRepository>().stats();
      if (mounted) setState(() => _stats = stats);
    } on ApiException {
      // 統計是附加資訊，讀不到時顯示「–」。
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _load();
  }

  Future<void> _copyCode(User user) async {
    await Clipboard.setData(ClipboardData(text: '#${user.userCode}'));
    if (mounted) context.notify('已複製使用者編號，朋友可以用它找到你');
  }

  Future<void> _logout() async {
    final confirmed = await confirm(
      context,
      title: '要登出嗎？',
      message: '還沒送出的草稿會留在這台裝置，重新登入後可以繼續寫。',
      confirmLabel: '登出',
    );
    if (confirmed && mounted) await context.read<AuthController>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    if (user == null) return const SizedBox();
    return RefreshIndicator(
      onRefresh: _load,
      child: ContentFrame(
        builder: (context, padding) => ListView(
          padding: padding.copyWith(bottom: Space.x8),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            PageHeader(
              title: '我的',
              actions: [
                IconButton(
                  onPressed: () => _open(const SettingsPage()),
                  tooltip: '設定',
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            const SizedBox(height: Space.x2),
            _identity(context, user),
            const SizedBox(height: Space.x6),
            ListenableBuilder(
              listenable: _sources,
              builder: (_, _) => _StatsRow(
                _stats,
                onWorks: () => _open(const MyWorksPage()),
                onCycles: () => _open(const CyclesPage()),
                onBookmarks: () => _open(const BookmarksPage()),
              ),
            ),
            const SizedBox(height: Space.x4),
            OptionRow(
              icon: Icons.article_outlined,
              title: '我的作品',
              onTap: () => _open(const MyWorksPage()),
            ),
            const Divider(),
            OptionRow(
              icon: Icons.bookmark_border,
              title: '收藏',
              onTap: () => _open(const BookmarksPage()),
            ),
            const Divider(),
            OptionRow(
              icon: Icons.calendar_today_outlined,
              title: '創作週期',
              onTap: () => _open(const CyclesPage()),
            ),
            const Divider(),
            OptionRow(icon: Icons.logout, title: '登出', onTap: _logout, trailing: const SizedBox()),
          ],
        ),
      ),
    );
  }

  Widget _identity(BuildContext context, User user) => Row(
    children: [
      Seal(initialOf(user.nickname), size: 64, filled: true),
      const SizedBox(width: Space.x4),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              user.nickname,
              style: context.type.heading,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              user.bio.isEmpty ? '還沒有自我介紹' : user.bio,
              style: context.type.caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            InkWell(
              onTap: () => _copyCode(user),
              borderRadius: Radii.control,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '#${user.userCode}',
                      style: context.type.captionStrong.copyWith(color: context.colors.goldInk),
                      semanticsLabel: '使用者編號 ${user.userCode}，點一下複製',
                    ),
                    const SizedBox(width: Space.x1),
                    Icon(Icons.copy, size: 14, color: context.colors.goldInk),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      FlushRight(
        child: IconButton(
          onPressed: () => showProfileSheet(context),
          tooltip: '編輯個人資料',
          icon: const Icon(Icons.edit_outlined),
        ),
      ),
    ],
  );
}

class _StatsRow extends StatelessWidget {
  const _StatsRow(
    this.stats, {
    required this.onWorks,
    required this.onCycles,
    required this.onBookmarks,
  });

  final ProfileStats? stats;
  final VoidCallback onWorks;
  final VoidCallback onCycles;
  final VoidCallback onBookmarks;

  @override
  Widget build(BuildContext context) {
    final stats = this.stats;
    final entries = [
      ('作品', stats?.works, onWorks),
      ('靈感', stats?.inspirations, null),
      ('週期', stats?.cycles, onCycles),
      ('收藏', stats?.bookmarks, onBookmarks),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.symmetric(horizontal: BorderSide(color: context.colors.rule)),
      ),
      child: Row(
        children: [
          for (final (label, value, onTap) in entries)
            Expanded(
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.x4),
                  child: MergeSemantics(
                    child: Column(
                      children: [
                        Text('${value ?? '–'}', style: context.type.title.copyWith(height: 1.2)),
                        Text(label, style: context.type.caption),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
