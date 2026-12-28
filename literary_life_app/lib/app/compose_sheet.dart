import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/widgets/sheet.dart';
import '../features/inspirations/inspiration_sheet.dart';
import '../features/inspirations/voice_sheet.dart';
import '../features/writing/draft_store.dart';
import '../features/writing/editor_page.dart';

enum _Choice { note, voice, write }

Future<void> showComposeSheet(BuildContext context) async {
  final choice = await showAppSheet<_Choice>(context, builder: (_) => const _ComposeSheet());
  if (!context.mounted) return;
  switch (choice) {
    case _Choice.note:
      await showInspirationSheet(context);
    case _Choice.voice:
      await showVoiceSheet(context);
    case _Choice.write:
      await openEditor(context);
    case null:
      break;
  }
}

class _ComposeSheet extends StatelessWidget {
  const _ComposeSheet();

  @override
  Widget build(BuildContext context) {
    final draft = context.read<DraftStore>().read(null);
    Widget row(IconData icon, String title, String subtitle, _Choice choice) => OptionRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: () => Navigator.pop(context, choice),
    );
    return SheetFrame(
      title: '今天想記下什麼？',
      child: Column(
        children: [
          row(Icons.edit_note, '記一筆靈感', '時間、地點、看見的事物與感受', _Choice.note),
          const Divider(),
          row(Icons.mic_none, '用說的', '錄一段話，自動整理成文字', _Choice.voice),
          const Divider(),
          if (draft == null)
            row(Icons.edit_outlined, '開始寫作', '打開一張空白的稿紙', _Choice.write)
          else
            row(
              Icons.edit_outlined,
              '繼續寫「${draft.draft.title.trim().isEmpty ? '未命名' : draft.draft.title.trim()}」',
              '上次編輯於 ${formatRelative(draft.savedAt)}',
              _Choice.write,
            ),
        ],
      ),
    );
  }
}
