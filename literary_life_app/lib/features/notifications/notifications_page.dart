import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/states.dart';
import '../../data/work_repository.dart';
import '../../models/records.dart';
import '../community/article_page.dart';
import '../friends/friends_page.dart';
import 'notification_controller.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationController>().refresh();
    });
  }

  Future<void> _open(AppNotification notification) async {
    final navigator = Navigator.of(context);
    final works = context.read<WorkRepository>();
    unawaited(context.read<NotificationController>().markRead(notification));
    if (notification.type.startsWith('friend')) {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => FriendsPage(showRequests: notification.type == 'friend_request'),
        ),
      );
      return;
    }
    final workId = notification.relatedWorkId;
    if (workId == null) return;
    try {
      final work = await works.get(workId);
      if (mounted) await openArticle(context, work);
    } on ApiException catch (error) {
      if (!mounted) return;
      final gone = error.kind == ApiErrorKind.notFound || error.statusCode == 403;
      context.notify(gone ? '這篇作品已經刪除或取消發布' : error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NotificationController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('通知'),
        actions: [
          TextButton(
            onPressed: controller.unread == 0
                ? null
                : () async {
                    try {
                      await controller.markAllRead();
                    } catch (error) {
                      if (context.mounted) context.notifyError(error);
                    }
                  },
            child: const Text('全部已讀'),
          ),
          const SizedBox(width: Space.x2),
        ],
      ),
      body: PagedView<AppNotification>(
        controller: controller,
        empty: const Notice(title: '目前沒有通知', message: '有好友邀請、作品分享或新的回應時會出現在這裡'),
        itemBuilder: (context, item, _) => _NotificationTile(item, onTap: () => _open(item)),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile(this.notification, {required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final read = notification.isRead;
    return Semantics(
      label: read ? null : '未讀',
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.x4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                switch (notification.type) {
                  'friend_request' => Icons.person_add_alt_outlined,
                  'friend_accepted' => Icons.people_outline,
                  'response' => Icons.chat_bubble_outline,
                  'share' => Icons.menu_book_outlined,
                  _ => Icons.notifications_none,
                },
                size: 22,
                color: read ? context.colors.inkFaint : context.colors.goldInk,
              ),
              const SizedBox(width: Space.x4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.body.isEmpty ? notification.title : notification.body,
                      style: context.type.body.copyWith(
                        fontWeight: read ? FontWeight.w400 : FontWeight.w600,
                        color: read ? context.colors.inkMuted : null,
                      ),
                    ),
                    Text(formatRelative(notification.createdAt), style: context.type.caption),
                  ],
                ),
              ),
              if (!read)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x2, left: Space.x3),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: context.colors.seal, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
