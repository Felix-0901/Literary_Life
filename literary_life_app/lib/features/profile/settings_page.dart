import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/version.dart';
import '../../core/theme/appearance_controller.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/sheet.dart';
import '../auth/auth_controller.dart';
import 'account_sheets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _logoutEverywhere(BuildContext context) async {
    final auth = context.read<AuthController>();
    final confirmed = await confirm(
      context,
      title: '登出所有裝置？',
      message: '包含這一台。適合在裝置遺失，或懷疑帳號被他人使用時。',
      confirmLabel: '全部登出',
    );
    if (!confirmed) return;
    try {
      await auth.logoutEverywhere();
    } catch (error) {
      if (context.mounted) context.notifyError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<AppearanceController>();
    final email = context.select<AuthController, String>((auth) => auth.user?.email ?? '');
    final reading = context.type.reading;
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ContentFrame(
        builder: (context, padding) => ListView(
          padding: padding.copyWith(top: Space.x2, bottom: Space.x8),
          children: [
            const SectionHeader('外觀'),
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('跟隨系統')),
                ButtonSegment(value: ThemeMode.light, label: Text('日間')),
                ButtonSegment(value: ThemeMode.dark, label: Text('夜讀')),
              ],
              selected: {appearance.mode},
              showSelectedIcon: false,
              onSelectionChanged: (selection) => appearance.setMode(selection.first),
            ),
            const SizedBox(height: Space.x6),
            const SectionHeader('閱讀字級'),
            SegmentedButton<double>(
              segments: [
                for (final (scale, label) in AppearanceController.readingScales)
                  ButtonSegment(value: scale, label: Text(label)),
              ],
              selected: {appearance.readingScale},
              showSelectedIcon: false,
              onSelectionChanged: (selection) => appearance.setReadingScale(selection.first),
            ),
            const SizedBox(height: Space.x4),
            Text(
              '行到水窮處，坐看雲起時。',
              style: reading.copyWith(fontSize: reading.fontSize! * appearance.readingScale),
            ),
            const SizedBox(height: Space.x6),
            const SectionHeader('帳號'),
            const Divider(),
            OptionRow(
              icon: Icons.person_outline,
              title: '編輯個人資料',
              subtitle: email,
              onTap: () => showProfileSheet(context),
            ),
            const Divider(),
            OptionRow(
              icon: Icons.lock_outline,
              title: '修改密碼',
              onTap: () => showPasswordSheet(context),
            ),
            const Divider(),
            OptionRow(
              icon: Icons.devices_outlined,
              title: '登出所有裝置',
              onTap: () => _logoutEverywhere(context),
            ),
            const Divider(),
            OptionRow(
              icon: Icons.delete_outline,
              title: '刪除帳號',
              destructive: true,
              onTap: () => showDeleteAccountSheet(context),
            ),
            const SizedBox(height: Space.x6),
            const SectionHeader('關於'),
            const Divider(),
            OptionRow(
              icon: Icons.article_outlined,
              title: '開放原始碼授權',
              onTap: () => showLicensePage(
                context: context,
                applicationName: '拾字日常',
                applicationVersion: appVersion,
                applicationIcon: const Padding(
                  padding: EdgeInsets.all(Space.x3),
                  child: Seal('拾', size: 56, filled: true),
                ),
                applicationLegalese: '以 MIT 授權釋出',
              ),
            ),
            const Divider(),
            const SizedBox(height: Space.x8),
            Text('拾字日常 $appVersion', style: context.type.caption, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
