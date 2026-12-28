import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/sheet.dart';
import '../../models/work.dart';
import '../cycles/cycle_controller.dart';
import 'editor_controller.dart';

/// 作品的分類、文體、標籤與所屬週期。變更立即生效，沒有「儲存」步驟。
Future<void> showDetailsSheet(BuildContext context, EditorController editor) {
  final cycles = context.read<CycleController>();
  if (!cycles.hasLoaded) cycles.load();
  return showAppSheet<void>(context, builder: (_) => _DetailsSheet(editor));
}

class _DetailsSheet extends StatefulWidget {
  const _DetailsSheet(this.editor);

  final EditorController editor;

  @override
  State<_DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<_DetailsSheet> {
  final _tag = TextEditingController();

  EditorController get _editor => widget.editor;

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  void _setType(WorkType type) => _editor.updateDetails(
    (draft) => type == WorkType.life
        ? draft.copyWith(type: type, genre: lifeGenre, completedCycleId: () => null)
        : draft.copyWith(type: type, genre: literaryGenres.first),
  );

  void _addTags() {
    final added = parseHashtags(_tag.text);
    _tag.clear();
    if (added.isEmpty) return;
    _editor.updateDetails(
      (draft) => draft.copyWith(hashtags: {...draft.hashtags, ...added}.toList()),
    );
  }

  void _setCycle(int? id) => _editor.updateDetails(
    // 靈感必須落在所選週期內，換週期後先前的選擇不再適用。
    (draft) => id == draft.completedCycleId
        ? draft
        : draft.copyWith(completedCycleId: () => id, inspirationIds: const []),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _editor,
    builder: (context, _) {
      final draft = _editor.draft;
      final cycles = context.watch<CycleController>().completed;
      return SheetFrame(
        title: '作品設定',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Field(
              label: '分類',
              child: SegmentedButton<WorkType>(
                segments: [
                  for (final type in WorkType.values)
                    ButtonSegment(value: type, label: Text(type.label)),
                ],
                selected: {draft.type},
                showSelectedIcon: false,
                onSelectionChanged: (selection) => _setType(selection.first),
              ),
            ),
            if (draft.type == WorkType.literary)
              _Field(
                label: '文體',
                child: Wrap(
                  spacing: Space.x2,
                  children: [
                    for (final genre in {...literaryGenres, draft.genre})
                      ChoiceChip(
                        label: Text(genre),
                        selected: genre == draft.genre,
                        onSelected: (_) =>
                            _editor.updateDetails((draft) => draft.copyWith(genre: genre)),
                      ),
                  ],
                ),
              ),
            _Field(
              label: '標籤',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (draft.hashtags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.x3),
                      child: Wrap(
                        spacing: Space.x2,
                        children: [
                          for (final tag in draft.hashtags)
                            InputChip(
                              label: Text('#$tag'),
                              deleteButtonTooltipMessage: '移除標籤',
                              onDeleted: () => _editor.updateDetails(
                                (draft) =>
                                    draft.copyWith(hashtags: [...draft.hashtags]..remove(tag)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  TextField(
                    controller: _tag,
                    onSubmitted: (_) => _addTags(),
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      hintText: '輸入後按完成，可用空白分隔多個',
                      suffixIcon: IconButton(
                        onPressed: _addTags,
                        tooltip: '加入標籤',
                        icon: const Icon(Icons.add, size: 20),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (draft.type == WorkType.literary && cycles.isNotEmpty)
              _Field(
                label: '這是哪個週期的成果',
                child: DropdownButtonFormField<int?>(
                  key: ValueKey(draft.completedCycleId),
                  initialValue: cycles.any((cycle) => cycle.id == draft.completedCycleId)
                      ? draft.completedCycleId
                      : null,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(child: Text('不指定')),
                    for (final cycle in cycles)
                      DropdownMenuItem(
                        value: cycle.id,
                        child: Text(
                          '${formatRange(cycle.startDate, cycle.endDate)}（${cycle.days} 天）',
                        ),
                      ),
                  ],
                  onChanged: _setCycle,
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: context.type.captionStrong),
        const SizedBox(height: Space.x2),
        child,
      ],
    ),
  );
}
