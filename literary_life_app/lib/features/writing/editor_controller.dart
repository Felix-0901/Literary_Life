import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/loadable.dart';
import '../../data/work_repository.dart';
import '../../models/work.dart';
import 'draft_store.dart';

enum EditorAction { saving, publishing, deleting }

/// 編輯器的狀態：目前內容、與後端版本的差異、本機暫存與 AI 改寫的復原。
class EditorController extends SafeNotifier {
  EditorController({
    required this._works,
    required this._drafts,
    this._work,
    this._cycleId,
    this.autosaveDelay = const Duration(milliseconds: 600),
  }) {
    final work = _work;
    _saved = work == null ? const WorkDraft() : WorkDraft.of(work);
    var initial = _saved;

    final stored = _drafts.read(work?.id);
    if (stored != null) {
      // 在其他裝置存過更新的版本時，以後端為準，不讓舊的暫存蓋回去。
      final outdated = work != null && stored.savedAt.isBefore(work.updatedAt);
      if (!outdated && !stored.draft.sameAs(_saved)) {
        initial = stored.draft;
        _restored = true;
      } else {
        unawaited(_drafts.clear(work?.id));
      }
    }
    _details = initial;
    title = TextEditingController(text: initial.title)..addListener(_onTextChanged);
    content = TextEditingController(text: initial.content)..addListener(_onTextChanged);
    _lastTitle = initial.title;
    _lastContent = initial.content;
  }

  final WorkRepository _works;
  final DraftStore _drafts;

  /// 建立新作品時歸屬的進行中週期。
  final int? _cycleId;
  final Duration autosaveDelay;

  late final TextEditingController title;
  late final TextEditingController content;
  late String _lastTitle;
  late String _lastContent;

  LiteraryWork? _work;
  late WorkDraft _saved;
  late WorkDraft _details;
  bool _restored = false;
  bool _stashed = false;
  EditorAction? _action;
  Timer? _autosave;

  LiteraryWork? get work => _work;
  bool get isPublished => _work?.isPublished ?? false;
  EditorAction? get action => _action;
  bool get isBusy => _action != null;

  /// 開啟時帶回了上次沒有儲存的內容。
  bool get wasRestored => _restored;

  /// 內容已寫入本機暫存。
  bool get isStashed => _stashed;

  WorkDraft get draft => _details.copyWith(title: title.text, content: content.text);
  bool get hasChanges => !draft.sameAs(_saved);

  void _onTextChanged() {
    // 游標移動也會觸發通知，內容沒變就不需要處理。
    if (title.text == _lastTitle && content.text == _lastContent) return;
    _lastTitle = title.text;
    _lastContent = content.text;
    _scheduleAutosave();
  }

  void updateDetails(WorkDraft Function(WorkDraft draft) change) {
    _details = change(_details);
    _scheduleAutosave();
  }

  void _scheduleAutosave() {
    _stashed = false;
    notifyListeners();
    _autosave?.cancel();
    _autosave = Timer(autosaveDelay, stash);
  }

  /// 立刻寫入本機暫存；離開頁面或 App 進入背景時呼叫。
  Future<void> stash() async {
    _autosave?.cancel();
    final current = draft;
    if (current.sameAs(_saved) || (_work == null && current.isBlank)) {
      await _drafts.clear(_work?.id);
      _stashed = false;
    } else {
      await _drafts.write(_work?.id, current);
      _stashed = true;
    }
    notifyListeners();
  }

  /// 放棄本機的修改，回到後端的版本。
  Future<void> discardChanges() async {
    _autosave?.cancel();
    _restored = false;
    replaceText(title: _saved.title, content: _saved.content);
    _details = _saved;
    _autosave?.cancel();
    await _drafts.clear(_work?.id);
    _stashed = false;
    notifyListeners();
  }

  /// 套用 AI 的結果。回傳可以完整復原的函式。
  VoidCallback replaceText({String? title, String? content}) {
    final before = (this.title.text, this.content.text);
    if (title != null) this.title.text = title;
    if (content != null) this.content.text = content;
    return () {
      if (isDisposed) return;
      this.title.text = before.$1;
      this.content.text = before.$2;
    };
  }

  Future<void> save() => _run(EditorAction.saving, _persist);

  Future<void> publish() => _run(EditorAction.publishing, () async {
    final work = await _persist();
    return _works.setPublished(work.id, value: true);
  });

  Future<void> unpublish() => _run(EditorAction.publishing, () async {
    final work = hasChanges ? await _persist() : _work!;
    return _works.setPublished(work.id, value: false);
  });

  Future<void> delete() => _run(EditorAction.deleting, () async {
    final work = _work!;
    await _works.delete(work.id);
    await _drafts.clear(work.id);
    return null;
  });

  Future<LiteraryWork> _persist() async {
    final current = draft;
    final existing = _work;
    final result = existing == null
        ? await _works.create(current, cycleId: current.type == WorkType.literary ? _cycleId : null)
        : await _works.update(existing.id, current);
    // 先記住已建立的作品：若接下來的發布失敗，重試時才不會再建立一篇。
    await _drafts.clear(existing?.id);
    _work = result;
    _saved = current;
    _restored = false;
    return result;
  }

  Future<void> _run(EditorAction action, Future<LiteraryWork?> Function() body) async {
    if (isBusy) return;
    _action = action;
    _autosave?.cancel();
    notifyListeners();
    try {
      final result = await body();
      if (result != null) _work = result;
      _stashed = false;
    } finally {
      _action = null;
      notifyListeners();
      // 送出期間使用者可能繼續打字，把差異留在本機。
      if (!isDisposed && action != EditorAction.deleting && hasChanges) _scheduleAutosave();
    }
  }

  @override
  void dispose() {
    _autosave?.cancel();
    title.dispose();
    content.dispose();
    super.dispose();
  }
}
