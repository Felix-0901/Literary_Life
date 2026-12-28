import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/format.dart';
import '../core/theme/tokens.dart';
import '../core/theme/typography.dart';
import '../core/widgets/sheet.dart';
import '../data/record_repositories.dart';
import '../features/auth/auth_controller.dart';
import '../models/records.dart';

/// 進入 App 時顯示目前的公告；使用者選過「今日不再顯示」且公告沒有更新則略過。
Future<void> showAnnouncementIfNeeded(BuildContext context) async {
  final userId = context.read<AuthController>().user?.id;
  final announcement = await context.read<SystemRepository>().activeAnnouncement();
  if (announcement == null || announcement.content.trim().isEmpty) return;

  final preferences = await SharedPreferences.getInstance();
  // 沿用 2.x 的鍵名，升級當天不會重複跳出已經關閉的公告。
  final dateKey = 'dismissed_announcement_date:$userId';
  final signatureKey = 'dismissed_announcement_signature_v2:$userId';
  final today = formatDate(DateTime.now()).replaceAll('.', '-');
  final dismissed =
      preferences.getString(dateKey) == today &&
      preferences.getString(signatureKey) == announcement.signature;
  if (dismissed || !context.mounted) return;

  final hideToday = await showAppSheet<bool>(
    context,
    builder: (_) => _AnnouncementSheet(announcement),
  );
  if (hideToday ?? false) {
    await preferences.setString(dateKey, today);
    await preferences.setString(signatureKey, announcement.signature);
  }
}

class _AnnouncementSheet extends StatelessWidget {
  const _AnnouncementSheet(this.announcement);

  final Announcement announcement;

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: announcement.title.trim().isEmpty ? '公告' : announcement.title.trim(),
    footer: Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('今日不再顯示'),
          ),
        ),
        const SizedBox(width: Space.x3),
        Expanded(
          child: FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('知道了'),
          ),
        ),
      ],
    ),
    child: SelectableText(announcement.content.trim(), style: context.type.body),
  );
}
