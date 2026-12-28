import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/appearance_controller.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../models/work.dart';
import '../community/feed_controller.dart';
import '../cycles/cycle_controller.dart';
import '../profile/my_works_controller.dart';
import 'assistant_sheet.dart';
import 'details_sheet.dart';
import 'draft_store.dart';
import 'editor_controller.dart';
import 'inspiration_picker.dart';

Future<void> openEditor(BuildContext context, {LiteraryWork? work}) => Navigator.push(
  context,
  MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => EditorPage(work: work)),
);

/// 全螢幕的寫作頁：只有標題、內文與底部一排工具。
class EditorPage extends StatefulWidget {
  const EditorPage({this.work, super.key});

  final LiteraryWork? work;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final EditorController _editor;
  late final AppLifecycleListener _lifecycle;
  final _titleFocus = FocusNode();
  final _contentFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _editor = EditorController(
      works: context.read(),
      drafts: context.read<DraftStore>(),
      work: widget.work,
      cycleId: context.read<CycleController>().active?.id,
    );
    _lifecycle = AppLifecycleListener(onInactive: _editor.stash);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _titleFocus.dispose();
    _contentFocus.dispose();
    _editor.dispose();
    super.dispose();
  }

  /// 通知顯示在工具列上方，不蓋住 AI 助手等按鈕。
  void _notify(String message, {String? actionLabel, VoidCallback? onAction}) => context.notify(
    message,
    actionLabel: actionLabel,
    onAction: onAction,
    clearance: _Toolbar.height,
  );

  bool _validate() {
    final draft = _editor.draft;
    if (draft.title.trim().isEmpty) {
      _titleFocus.requestFocus();
      _notify('先給作品一個標題');
      return false;
    }
    if (draft.content.trim().isEmpty) {
      _contentFocus.requestFocus();
      _notify('內文還是空的');
      return false;
    }
    return true;
  }

  Future<bool> _attempt(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) _notify(ApiException.describe(error));
      return false;
    }
    if (!mounted) return false;
    // 作品清單與社群動態在其他頁面，內容已經改變。
    context.read<MyWorksController>().refreshIfLoaded();
    context.read<FeedController>().refreshIfLoaded();
    return true;
  }

  Future<void> _save() async {
    if (!_validate()) return;
    final published = _editor.isPublished;
    if (await _attempt(_editor.save) && mounted) {
      _notify(published ? '已更新發布的作品' : '已存成草稿，只有你看得到');
    }
  }

  Future<void> _publish() async {
    if (!_validate()) return;
    if (await _attempt(_editor.publish)) _leave('作品已發布');
  }

  Future<void> _unpublish() async {
    final confirmed = await confirm(
      context,
      title: '取消發布？',
      message: '作品會從社群消失，變回只有你看得到的草稿。你直接分享過的好友與群組仍然可以閱讀。',
      confirmLabel: '取消發布',
    );
    if (confirmed && await _attempt(_editor.unpublish) && mounted) _notify('已取消發布');
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: '刪除這篇作品？',
      message: '內文、回應與分享紀錄都會刪除，無法復原。',
      confirmLabel: '刪除',
      destructive: true,
    );
    if (confirmed && await _attempt(_editor.delete)) _leave('作品已刪除');
  }

  void _leave(String message) {
    if (!mounted) return;
    final host = Navigator.of(context).context;
    Navigator.pop(context);
    if (host.mounted) host.notify(message);
  }

  /// 離開不需要確認：沒有送出的內容已經存在這台裝置上。
  Future<void> _close() async {
    await _editor.stash();
    if (!mounted) return;
    _editor.isStashed ? _leave('已暫存在這台裝置，隨時可以繼續寫') : Navigator.pop(context);
  }

  void _applyFromAssistant({String? title, String? content}) {
    final undo = _editor.replaceText(title: title, content: content);
    _notify('已套用', actionLabel: '復原', onAction: undo);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_editor.isBusy) _close();
    },
    child: ListenableBuilder(
      listenable: _editor,
      builder: (context, _) => Scaffold(
        appBar: _appBar(context),
        body: Column(
          children: [
            Expanded(child: _paper(context)),
            _Toolbar(
              editor: _editor,
              onAssist: () =>
                  showAssistantSheet(context, editor: _editor, onApply: _applyFromAssistant),
            ),
          ],
        ),
      ),
    ),
  );

  PreferredSizeWidget _appBar(BuildContext context) {
    final busy = _editor.isBusy;
    final published = _editor.isPublished;
    return AppBar(
      leading: IconButton(
        onPressed: busy ? null : _close,
        tooltip: '關閉',
        icon: const Icon(Icons.close),
      ),
      centerTitle: false,
      titleSpacing: 0,
      title: _Status(_editor),
      actions: [
        if (!published)
          TextButton(
            onPressed: busy || !_editor.hasChanges ? null : _save,
            child: const Text('儲存'),
          ),
        const SizedBox(width: Space.x1),
        FilledButton(
          onPressed: busy || (published && !_editor.hasChanges)
              ? null
              : (published ? _save : _publish),
          style: FilledButton.styleFrom(
            minimumSize: const Size(64, 40),
            padding: const EdgeInsets.symmetric(horizontal: Space.x4),
          ),
          child: Text(published ? '更新' : '發布'),
        ),
        if (_editor.work == null)
          const SizedBox(width: Space.x4)
        else
          PopupMenuButton<VoidCallback>(
            tooltip: '更多',
            enabled: !busy,
            onSelected: (action) => action(),
            itemBuilder: (context) => [
              if (published) PopupMenuItem(value: _unpublish, child: const Text('取消發布')),
              PopupMenuItem(
                value: _delete,
                child: Text('刪除作品', style: TextStyle(color: context.colors.seal)),
              ),
            ],
          ),
      ],
    );
  }

  Widget _paper(BuildContext context) {
    final scale = context.select<AppearanceController, double>((value) => value.readingScale);
    final reading = context.type.reading;
    final body = reading.copyWith(fontSize: reading.fontSize! * scale);
    const bare = InputDecoration(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      contentPadding: EdgeInsets.zero,
      counterText: '',
    );
    return ContentFrame(
      maxWidth: Measure.reading,
      builder: (context, padding) => GestureDetector(
        // 點稿紙下方的空白處也能接著寫。
        behavior: HitTestBehavior.opaque,
        onTap: _contentFocus.requestFocus,
        child: SingleChildScrollView(
          padding: padding.copyWith(top: Space.x4, bottom: Space.x12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_editor.wasRestored)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: Row(
                    children: [
                      Expanded(child: Text('已帶回上次還沒儲存的內容', style: context.type.caption)),
                      QuietLink('捨棄', onPressed: _discard),
                    ],
                  ),
                ),
              TextField(
                controller: _editor.title,
                focusNode: _titleFocus,
                autofocus: _editor.work == null && !_editor.wasRestored,
                maxLength: 200,
                maxLines: null,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _contentFocus.requestFocus(),
                style: context.type.display,
                decoration: bare.copyWith(
                  hintText: '標題',
                  hintStyle: context.type.display.copyWith(
                    color: context.colors.inkFaint.withValues(alpha: 0.6),
                  ),
                ),
              ),
              const SizedBox(height: Space.x4),
              TextField(
                controller: _editor.content,
                focusNode: _contentFocus,
                minLines: 12,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                scrollPadding: const EdgeInsets.all(Space.x12),
                style: body,
                decoration: bare.copyWith(
                  hintText: '從一個畫面、一句話開始。',
                  hintStyle: body.copyWith(color: context.colors.inkFaint.withValues(alpha: 0.7)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _discard() async {
    final confirmed = await confirm(
      context,
      title: '捨棄暫存的內容？',
      message: widget.work == null ? '會回到一張空白的稿紙。' : '會回到上次儲存的版本。',
      confirmLabel: '捨棄',
      destructive: true,
    );
    if (confirmed) await _editor.discardChanges();
  }
}

/// 標題列左側：目前狀態與字數。
class _Status extends StatelessWidget {
  const _Status(this.editor);

  final EditorController editor;

  @override
  Widget build(BuildContext context) {
    final state = switch (editor.action) {
      EditorAction.saving => '儲存中',
      EditorAction.publishing => '處理中',
      EditorAction.deleting => '刪除中',
      null when editor.hasChanges => editor.isStashed ? '已暫存' : '',
      null when editor.work == null => '',
      null => editor.isPublished ? '已發布' : '草稿',
    };
    final count = '${countCharacters(editor.content.text)} 字';
    return Text(
      state.isEmpty ? count : '$state・$count',
      style: context.type.caption,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.editor, required this.onAssist});

  static const double height = 56;

  final EditorController editor;
  final VoidCallback onAssist;

  @override
  Widget build(BuildContext context) {
    final draft = editor.draft;
    final linked = draft.inspirationIds.length;
    Widget tool(IconData icon, String label, VoidCallback onPressed) => Expanded(
      child: TextButton.icon(
        onPressed: editor.isBusy ? null : onPressed,
        style: TextButton.styleFrom(
          foregroundColor: context.colors.inkMuted,
          padding: EdgeInsets.zero,
          textStyle: context.type.captionStrong,
        ),
        icon: Icon(icon, size: 20),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.rule)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Measure.reading),
              child: Row(
                children: [
                  tool(Icons.auto_fix_high, 'AI 助手', onAssist),
                  tool(
                    Icons.auto_awesome_outlined,
                    linked == 0 ? '靈感' : '靈感 $linked',
                    () => pickInspirations(context, editor),
                  ),
                  tool(
                    Icons.tune,
                    draft.type == WorkType.life ? lifeGenre : draft.genre,
                    () => showDetailsSheet(context, editor),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
