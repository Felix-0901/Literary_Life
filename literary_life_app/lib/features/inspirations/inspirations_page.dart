import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/record_repositories.dart';
import '../../models/records.dart';
import 'inspiration_controller.dart';
import 'inspiration_sheet.dart';
import 'inspiration_tile.dart';
import 'voice_sheet.dart';

class InspirationsPage extends StatelessWidget {
  const InspirationsPage({super.key});

  Future<bool> _confirmDelete(BuildContext context, Inspiration item) async {
    final controller = context.read<InspirationController>();
    final confirmed = await confirm(
      context,
      title: '刪除這筆靈感？',
      message: '刪除後無法復原，已經寫成的作品不受影響。',
      confirmLabel: '刪除',
      destructive: true,
    );
    if (!confirmed) return false;
    try {
      await controller.delete(item.id);
    } catch (error) {
      if (context.mounted) context.notifyError(error);
    }
    // 清單由 controller 更新；回傳 false 讓失敗時項目留在原位。
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<InspirationController>();
    return PagedView<Inspiration>(
      controller: controller,
      header: const _Header(),
      empty: controller.filter.isEmpty
          ? Notice(
              title: '還沒有靈感',
              message: '一句聽到的話、一個經過的店面，\n都可以先記下來。',
              actionLabel: '記一筆靈感',
              onAction: () => showInspirationSheet(context),
            )
          : const Notice(title: '找不到符合的靈感', message: '換個字詞，或清除部分條件再試一次'),
      itemBuilder: (context, item, index) {
        final previous = index == 0 ? null : controller.items[index - 1];
        return Dismissible(
          key: ValueKey(item.id),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => _confirmDelete(context, item),
          background: Align(
            alignment: Alignment.centerRight,
            child: Icon(Icons.delete_outline, color: context.colors.seal),
          ),
          child: InspirationTile(
            item,
            showDate:
                previous == null || !InspirationTile.sameDay(previous.eventTime, item.eventTime),
            onTap: () => showInspirationSheet(context, inspiration: item),
          ),
        );
      },
    );
  }
}

class _Header extends StatefulWidget {
  const _Header();

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  late final _search = TextEditingController(
    text: context.read<InspirationController>().filter.keyword,
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _apply(text));
    setState(() {});
  }

  void _apply(String text) {
    _debounce?.cancel();
    final controller = context.read<InspirationController>();
    if (text.trim() == controller.filter.keyword) return;
    controller.applyFilter(controller.filter.withKeyword(text.trim()));
  }

  Future<void> _openFilters() async {
    final controller = context.read<InspirationController>();
    final filter = await showAppSheet<InspirationFilter>(
      context,
      builder: (_) => _FilterSheet(controller.filter),
    );
    if (filter != null) await controller.applyFilter(filter);
  }

  @override
  Widget build(BuildContext context) {
    final detailCount = context.select<InspirationController, int>(
      (controller) => controller.filter.detailCount,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x2),
      child: Column(
        children: [
          PageHeader(
            title: '靈感',
            actions: [
              IconButton(
                onPressed: () => showVoiceSheet(context),
                tooltip: '用說的',
                icon: const Icon(Icons.mic_none),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: _onChanged,
                  onSubmitted: _apply,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: '搜尋靈感',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _search.clear();
                              setState(() {});
                              _apply('');
                            },
                            tooltip: '清除',
                            icon: const Icon(Icons.close, size: 18),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: Space.x2),
              OutlinedButton(
                onPressed: _openFilters,
                style: OutlinedButton.styleFrom(
                  backgroundColor: detailCount == 0 ? null : context.colors.wash,
                  padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                ),
                child: Text(detailCount == 0 ? '條件' : '條件 $detailCount'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet(this.initial);

  final InspirationFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final _location = TextEditingController(text: widget.initial.location);
  late final _feeling = TextEditingController(text: widget.initial.feeling);
  late final _subject = TextEditingController(text: widget.initial.subject);
  late final _tag = TextEditingController(text: widget.initial.tag);

  @override
  void dispose() {
    for (final controller in [_location, _feeling, _subject, _tag]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _apply() => Navigator.pop(
    context,
    InspirationFilter(
      keyword: widget.initial.keyword,
      location: _location.text.trim(),
      feeling: _feeling.text.trim(),
      subject: _subject.text.trim(),
      tag: _tag.text.trim(),
    ),
  );

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '搜尋條件',
    footer: Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () =>
                Navigator.pop(context, InspirationFilter(keyword: widget.initial.keyword)),
            child: const Text('清除條件'),
          ),
        ),
        const SizedBox(width: Space.x3),
        Expanded(
          child: FilledButton(onPressed: _apply, child: const Text('套用')),
        ),
      ],
    ),
    child: Column(
      children: [
        for (final (controller, label) in [
          (_subject, '事件或物品'),
          (_feeling, '感受'),
          (_location, '地點'),
          (_tag, '關鍵字'),
        ])
          Padding(
            padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x2),
            child: TextField(
              controller: controller,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _apply(),
              decoration: InputDecoration(labelText: label),
            ),
          ),
      ],
    ),
  );
}
