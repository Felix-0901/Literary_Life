import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/ai_repository.dart';
import '../../data/record_repositories.dart';
import 'editor_controller.dart';
import 'inspiration_picker.dart';

typedef ApplyText = void Function({String? title, String? content});

/// AI 助手。結果一律先預覽，由使用者決定是否採用；採用後仍可復原。
Future<void> showAssistantSheet(
  BuildContext context, {
  required EditorController editor,
  required ApplyText onApply,
}) => showAppSheet<void>(
  context,
  builder: (_) => _AssistantSheet(editor: editor, onApply: onApply),
);

sealed class _View {}

class _Menu extends _View {}

class _Working extends _View {
  _Working(this.message);
  final String message;
}

class _Failed extends _View {
  _Failed(this.message, this.retry);
  final String message;
  final VoidCallback retry;
}

class _Titles extends _View {
  _Titles(this.titles);
  final List<String> titles;
}

class _Preview extends _View {
  _Preview({required this.heading, required this.content, this.title});
  final String heading;
  final String? title;
  final String content;
}

class _AssistantSheet extends StatefulWidget {
  const _AssistantSheet({required this.editor, required this.onApply});

  final EditorController editor;
  final ApplyText onApply;

  @override
  State<_AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<_AssistantSheet> {
  _View _view = _Menu();

  Future<void> _ask(String message, Future<_View> Function() request) async {
    setState(() => _view = _Working(message));
    _View result;
    try {
      result = await request();
    } catch (error) {
      result = _Failed(ApiException.describe(error), () => _ask(message, request));
    }
    if (mounted) setState(() => _view = result);
  }

  Future<void> _suggestTitles() {
    final ai = context.read<AiRepository>();
    return _ask('正在讀你的文章', () async => _Titles(await ai.suggestTitles(widget.editor.draft)));
  }

  Future<void> _polish() {
    final ai = context.read<AiRepository>();
    return _ask(
      '正在潤飾，長一點的文章需要一分鐘左右',
      () async => _Preview(heading: '潤飾結果', content: await ai.polish(widget.editor.draft)),
    );
  }

  Future<void> _draftFromInspirations() async {
    final ai = context.read<AiRepository>();
    final inspirations = context.read<InspirationRepository>();
    final picked = {
      for (final item in await pickInspirations(context, widget.editor)) item.id: item,
    };
    final ids = widget.editor.draft.inspirationIds;
    if (ids.isEmpty || !mounted) return;
    await _ask('正在寫初稿，大約需要半分鐘', () async {
      // 先前選過、這次沒有捲到的靈感尚未載入內容。
      if (ids.any((id) => !picked.containsKey(id))) {
        for (final item in await inspirations.list(limit: 100)) {
          picked[item.id] = item;
        }
      }
      final result = await ai.draftFrom([for (final id in ids) ?picked[id]], widget.editor.draft);
      return _Preview(heading: '初稿', title: result.title, content: result.content);
    });
  }

  void _apply({String? title, String? content}) {
    Navigator.pop(context);
    widget.onApply(title: title, content: content);
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    void back() => setState(() => _view = _Menu());
    return switch (view) {
      _Menu() => SheetFrame(title: 'AI 助手', child: _menu(context)),
      _Working(:final message) => SheetFrame(
        title: 'AI 助手',
        child: Column(
          children: [
            const LoadingIndicatorBox(),
            Text(message, style: context.type.caption),
            const SizedBox(height: Space.x8),
          ],
        ),
      ),
      _Failed(:final message, :final retry) => SheetFrame(
        title: 'AI 助手',
        onBack: back,
        child: Notice.error(message: message, onRetry: retry),
      ),
      _Titles(:final titles) => SheetFrame(
        title: '選一個標題',
        onBack: back,
        child: Column(
          children: [
            for (final (index, title) in titles.indexed) ...[
              if (index > 0) const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 56,
                title: Text(title, style: context.type.section),
                onTap: () => _apply(title: title),
              ),
            ],
          ],
        ),
      ),
      _Preview(:final heading, :final title, :final content) => SheetFrame(
        title: heading,
        onBack: back,
        footer: FilledButton(
          onPressed: () => _apply(title: title, content: content),
          child: Text(widget.editor.content.text.trim().isEmpty ? '放進稿紙' : '取代目前的內文'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Text(title, style: context.type.heading),
              const SizedBox(height: Space.x3),
            ],
            SelectableText(content, style: context.type.reading.copyWith(fontSize: 16)),
          ],
        ),
      ),
    };
  }

  Widget _menu(BuildContext context) {
    final length = widget.editor.content.text.trim().length;
    final hasText = length > 0;
    final tooLong = length > AiRepository.maxContextLength;
    final reason = !hasText
        ? '先寫一點內文才能使用'
        : tooLong
        ? '內文超過 ${AiRepository.maxContextLength} 字，請分段處理'
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OptionRow(
          icon: Icons.title,
          title: '擬標題',
          subtitle: reason ?? '依內文提供三個標題',
          onTap: reason == null ? _suggestTitles : null,
        ),
        const Divider(),
        OptionRow(
          icon: Icons.auto_fix_high,
          title: '潤飾全文',
          subtitle: reason ?? '保留原意與分段，只調整遣詞與節奏',
          onTap: reason == null ? _polish : null,
        ),
        const Divider(),
        OptionRow(
          icon: Icons.auto_awesome_outlined,
          title: '從靈感寫初稿',
          subtitle: '挑選幾筆靈感，寫成可以接著改的草稿',
          onTap: _draftFromInspirations,
        ),
        const SizedBox(height: Space.x3),
        Text('使用時，內文或靈感會傳送給 AI 服務處理。', style: context.type.caption),
      ],
    );
  }
}
