import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/shell.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../auth/auth_controller.dart';
import '../cycles/cycle_controller.dart';
import '../cycles/cycle_progress.dart';
import '../cycles/cycles_page.dart';
import '../cycles/start_cycle_sheet.dart';
import '../inspirations/inspiration_controller.dart';
import '../inspirations/inspiration_sheet.dart';
import '../inspirations/inspiration_tile.dart';
import '../notifications/notification_controller.dart';
import '../notifications/notifications_page.dart';
import 'quote_controller.dart';
import 'quote_panel.dart';

String greetingFor(DateTime now) => switch (now.hour) {
  < 5 => '夜深了',
  < 11 => '早安',
  < 14 => '午安',
  < 18 => '午後好',
  _ => '晚安',
};

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => context.read<QuoteController>().loadDaily());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() => Future.wait([
    context.read<QuoteController>().loadDaily(),
    context.read<CycleController>().load(),
    context.read<InspirationController>().loadRecent(),
    context.read<NotificationController>().refreshUnread(),
  ]);

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _load,
    color: context.colors.goldInk,
    backgroundColor: context.colors.surface,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final spread = constraints.maxWidth >= Breakpoints.spread - 88;
        return ContentFrame(
          maxWidth: spread ? 1000 : Measure.list,
          builder: (context, padding) => ListView(
            padding: padding.copyWith(bottom: Space.x8),
            physics: const AlwaysScrollableScrollPhysics(),
            children: spread
                ? const [
                    _Masthead(),
                    SizedBox(height: Space.x4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _RecentInspirations()),
                        SizedBox(width: Space.x12),
                        SizedBox(
                          width: 344,
                          child: Column(
                            children: [
                              QuotePanel(),
                              SizedBox(height: Space.x6),
                              _CycleStrip(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ]
                : const [
                    _Masthead(),
                    SizedBox(height: Space.x2),
                    QuotePanel(),
                    SizedBox(height: Space.x5),
                    _CycleStrip(),
                    SizedBox(height: Space.x4),
                    _RecentInspirations(),
                  ],
          ),
        );
      },
    ),
  );
}

class _Masthead extends StatelessWidget {
  const _Masthead();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final nickname = context.select<AuthController, String>((auth) => auth.user?.nickname ?? '');
    final unread = context.select<NotificationController, int>((value) => value.unread);
    return PageHeader(
      kicker: formatFullDay(now),
      title: '${greetingFor(now)}，$nickname',
      actions: [
        IconButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const NotificationsPage()),
          ),
          tooltip: unread == 0 ? '通知' : '通知，$unread 則未讀',
          icon: Badge(
            isLabelVisible: unread > 0,
            smallSize: 8,
            backgroundColor: context.colors.seal,
            child: const Icon(Icons.notifications_none),
          ),
        ),
      ],
    );
  }
}

class _CycleStrip extends StatelessWidget {
  const _CycleStrip();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CycleController>();
    // 尚未知道有沒有週期之前先不顯示，避免「開始週期」一閃而過。
    if (!controller.hasLoaded) return const SizedBox();
    final active = controller.active;
    if (active == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border.symmetric(horizontal: BorderSide(color: context.colors.rule)),
        ),
        child: OptionRow(
          icon: Icons.calendar_today_outlined,
          title: '開始一個創作週期',
          subtitle: '給自己幾天，固定記下一點東西',
          onTap: () => showStartCycleSheet(context),
        ),
      );
    }
    return InkWell(
      onTap: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const CyclesPage())),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.x3),
        child: CycleProgress(active),
      ),
    );
  }
}

class _RecentInspirations extends StatelessWidget {
  const _RecentInspirations();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<InspirationController>();
    final recent = controller.recent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          '最近的靈感',
          action: recent.isEmpty
              ? null
              : QuietLink('查看全部', onPressed: () => AppShell.select(context, ShellTab.inspirations)),
        ),
        const Divider(),
        if (controller.isRecentLoading)
          const ListPlaceholder(count: 2)
        else if (controller.recentError case final error?)
          Notice.error(message: error, onRetry: controller.loadRecent)
        else if (recent.isEmpty)
          Notice(
            title: '還沒有靈感',
            message: '今天看見了什麼？先寫下一句就好。',
            actionLabel: '記一筆靈感',
            onAction: () => showInspirationSheet(context),
          )
        else
          for (final (index, item) in recent.indexed) ...[
            if (index > 0) const Divider(),
            InspirationTile(
              item,
              showDate:
                  index == 0 ||
                  !InspirationTile.sameDay(recent[index - 1].eventTime, item.eventTime),
              onTap: () => showInspirationSheet(context, inspiration: item),
            ),
          ],
      ],
    );
  }
}
