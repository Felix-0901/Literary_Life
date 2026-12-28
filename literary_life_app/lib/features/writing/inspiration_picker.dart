import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/loadable.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/record_repositories.dart';
import '../../models/records.dart';
import 'editor_controller.dart';

class _PickerController extends PagedController<Inspiration> {
  _PickerController(this._repository, this._cycleId);

  final InspirationRepository _repository;
  final int? _cycleId;

  @override
  Future<List<Inspiration>> fetchPage(int skip, int limit) =>
      _repository.list(cycleId: _cycleId, skip: skip, limit: limit);
}

/// 選擇作品的靈感來源。回傳目前選取、且已經載入內容的靈感，供 AI 使用。
Future<List<Inspiration>> pickInspirations(BuildContext context, EditorController editor) async {
  final loaded = <int, Inspiration>{};
  await showAppSheet<void>(
    context,
    builder: (_) => _InspirationPicker(editor: editor, loaded: loaded),
  );
  return [for (final id in editor.draft.inspirationIds) ?loaded[id]];
}

class _InspirationPicker extends StatefulWidget {
  const _InspirationPicker({required this.editor, required this.loaded});

  final EditorController editor;
  final Map<int, Inspiration> loaded;

  @override
  State<_InspirationPicker> createState() => _InspirationPickerState();
}

class _InspirationPickerState extends State<_InspirationPicker> {
  late final _controller = _PickerController(
    context.read<InspirationRepository>(),
    widget.editor.draft.completedCycleId,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle(Inspiration item, bool selected) => widget.editor.updateDetails(
    (draft) => draft.copyWith(
      inspirationIds: selected
          ? [...draft.inspirationIds, item.id]
          : [
              for (final id in draft.inspirationIds)
                if (id != item.id) id,
            ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.editor,
    builder: (context, _) {
      final selected = widget.editor.draft.inspirationIds.toSet();
      return SheetFrame(
        title: '選擇靈感來源',
        scrollable: false,
        footer: FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(selected.isEmpty ? '完成' : '完成（已選 ${selected.length}）'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.editor.draft.completedCycleId == null
                  ? '作品發布後，讀者也能看到你選的靈感。'
                  : '只列出所選週期內的靈感。作品發布後，讀者也能看到。',
              style: context.type.caption,
            ),
            const SizedBox(height: Space.x2),
            Flexible(
              child: PagedView<Inspiration>(
                controller: _controller,
                maxWidth: double.infinity,
                gutter: 0,
                empty: const Notice(title: '沒有可以選的靈感', message: '先記下幾筆，再回來挑選'),
                itemBuilder: (context, item, _) {
                  widget.loaded[item.id] = item;
                  return CheckRow(
                    value: selected.contains(item.id),
                    onChanged: (value) => _toggle(item, value),
                    title: Text(
                      item.headline,
                      style: context.type.section,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: [
                      formatDate(item.eventTime),
                      if (item.location.isNotEmpty) item.location,
                      if (item.feeling.isNotEmpty) item.feeling,
                    ].join('・'),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}
