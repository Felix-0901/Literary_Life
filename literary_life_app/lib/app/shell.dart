import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/tokens.dart';
import '../core/theme/typography.dart';
import '../core/widgets/frame.dart';
import '../features/community/community_page.dart';
import '../features/home/home_page.dart';
import '../features/inspirations/inspirations_page.dart';
import '../features/notifications/notification_controller.dart';
import '../features/profile/profile_page.dart';
import 'announcement.dart';
import 'compose_sheet.dart';

enum ShellTab {
  home('首頁', Icons.home_outlined, Icons.home),
  inspirations('靈感', Icons.auto_awesome_outlined, Icons.auto_awesome),
  community('社群', Icons.menu_book_outlined, Icons.menu_book),
  profile('我的', Icons.person_outline, Icons.person);

  const ShellTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// 登入後的主畫面。手機為底部導覽，寬螢幕為側邊導覽；切換時各分頁保留捲動位置。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  /// 讓分頁內的元件切換到另一個分頁，例如首頁的「查看全部」。
  static void select(BuildContext context, ShellTab tab) =>
      context.findAncestorStateOfType<_AppShellState>()!._select(tab);

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _visited = {ShellTab.home};
  final _scrollControllers = {for (final tab in ShellTab.values) tab: ScrollController()};
  late final AppLifecycleListener _lifecycle;
  ShellTab _current = ShellTab.home;

  @override
  void initState() {
    super.initState();
    final notifications = context.read<NotificationController>();
    _lifecycle = AppLifecycleListener(
      onResume: notifications.startPolling,
      onPause: notifications.stopPolling,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      notifications.startPolling();
      showAnnouncementIfNeeded(context);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _select(ShellTab tab) {
    if (tab == _current) {
      final controller = _scrollControllers[tab]!;
      if (controller.hasClients) {
        controller.animateTo(0, duration: Motion.standard, curve: Motion.curve);
      }
      return;
    }
    setState(() {
      _current = tab;
      _visited.add(tab);
    });
  }

  Widget _page(ShellTab tab) => switch (tab) {
    ShellTab.home => const HomePage(),
    ShellTab.inspirations => const InspirationsPage(),
    ShellTab.community => const CommunityPage(),
    ShellTab.profile => const ProfilePage(),
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.wide;
    final body = SafeArea(
      bottom: false,
      left: !wide,
      child: IndexedStack(
        index: _current.index,
        children: [
          for (final tab in ShellTab.values)
            // 還沒看過的分頁先不建立，啟動時只需要載入首頁的資料。
            if (_visited.contains(tab))
              TickerMode(
                enabled: tab == _current,
                child: PrimaryScrollController(
                  controller: _scrollControllers[tab]!,
                  automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
                  child: _page(tab),
                ),
              )
            else
              const SizedBox(),
        ],
      ),
    );
    if (wide) {
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SideNavigation(current: _current, onSelect: _select),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: _BottomNavigation(current: _current, onSelect: _select),
    );
  }
}

/// 五個等寬的格子，中間一格是「新增」，因此永遠在螢幕正中央。
class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({required this.current, required this.onSelect});

  final ShellTab current;
  final ValueChanged<ShellTab> onSelect;

  @override
  Widget build(BuildContext context) {
    Widget item(ShellTab tab) => Expanded(
      child: _NavigationItem(tab: tab, selected: tab == current, onTap: () => onSelect(tab)),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.paper,
        border: Border(top: BorderSide(color: context.colors.rule)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              item(ShellTab.home),
              item(ShellTab.inspirations),
              const Expanded(child: Center(child: _ComposeButton())),
              item(ShellTab.community),
              item(ShellTab.profile),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideNavigation extends StatelessWidget {
  const _SideNavigation({required this.current, required this.onSelect});

  final ShellTab current;
  final ValueChanged<ShellTab> onSelect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(right: BorderSide(color: context.colors.rule)),
    ),
    child: SafeArea(
      right: false,
      child: SizedBox(
        width: 88,
        child: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: Space.x6),
              const Seal('拾', filled: true),
              const SizedBox(height: Space.x8),
              const _ComposeButton(),
              const SizedBox(height: Space.x5),
              for (final tab in ShellTab.values)
                SizedBox(
                  width: double.infinity,
                  height: 72,
                  child: _NavigationItem(
                    tab: tab,
                    selected: tab == current,
                    onTap: () => onSelect(tab),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({required this.tab, required this.selected, required this.onTap});

  final ShellTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.colors.ink : context.colors.inkFaint;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? tab.activeIcon : tab.icon, size: 24, color: color),
            const SizedBox(height: 2),
            // 導覽列高度固定，字級放大時由長按提示與語意標籤補足。
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: Text(
                tab.label,
                style: context.type.caption.copyWith(
                  fontSize: 12,
                  height: 1.3,
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposeButton extends StatelessWidget {
  const _ComposeButton();

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: minTapTarget,
    child: IconButton.filled(
      onPressed: () => showComposeSheet(context),
      tooltip: '新增',
      iconSize: 26,
      icon: const Icon(Icons.add),
    ),
  );
}
