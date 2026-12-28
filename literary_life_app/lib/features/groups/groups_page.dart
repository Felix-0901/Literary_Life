import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/loadable.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/social_repository.dart';
import '../../models/social.dart';
import 'group_page.dart';

class _GroupsController extends PagedController<Group> {
  // 後端一次回傳全部群組，不分頁。
  _GroupsController(this._repository) : super(pageSize: 1 << 20);

  final GroupRepository _repository;

  @override
  Future<List<Group>> fetchPage(int skip, int limit) => _repository.list();
}

class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  late final _controller = _GroupsController(context.read());

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openForm({required bool join}) async {
    final done = await showAppSheet<bool>(
      context,
      builder: (_) => join ? const _JoinSheet() : const _CreateSheet(),
    );
    if (done ?? false) await _controller.refresh();
  }

  Future<void> _open(Group group) async {
    final left = await Navigator.push(
      context,
      MaterialPageRoute<bool>(builder: (_) => GroupPage(group)),
    );
    if (left ?? false) await _controller.refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('群組')),
    body: PagedView<Group>(
      controller: _controller,
      header: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.x4),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _openForm(join: true),
                child: const Text('輸入代碼加入'),
              ),
            ),
            const SizedBox(width: Space.x3),
            Expanded(
              child: FilledButton(
                onPressed: () => _openForm(join: false),
                child: const Text('建立群組'),
              ),
            ),
          ],
        ),
      ),
      empty: const Notice(title: '還沒有群組', message: '和幾個朋友約好一起寫，互相交換作品'),
      itemBuilder: (context, group, _) => InkWell(
        onTap: () => _open(group),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.x4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      style: context.type.section,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (group.description.isNotEmpty)
                      Text(
                        group.description,
                        style: context.type.caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Space.x4),
              Text('${group.memberCount} 人', style: context.type.caption),
              Transform.translate(
                offset: const Offset(6, 0),
                child: Icon(Icons.chevron_right, size: 20, color: context.colors.inkFaint),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 建立與加入共用的送出流程。
mixin _SubmitForm<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? error;

  Future<void> submit(Future<void> Function(GroupRepository groups) action, String done) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action(context.read<GroupRepository>());
      if (!mounted) return;
      final host = Navigator.of(context).context;
      Navigator.pop(context, true);
      if (host.mounted) host.notify(done);
    } catch (reason) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = ApiException.describe(reason);
      });
    }
  }
}

class _CreateSheet extends StatefulWidget {
  const _CreateSheet();

  @override
  State<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends State<_CreateSheet> with _SubmitForm {
  final _name = TextEditingController();
  final _description = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => error = '請輸入群組名稱');
      return;
    }
    submit((groups) => groups.create(_name.text.trim(), _description.text.trim()), '群組已建立');
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '建立群組',
    footer: SubmitButton(label: '建立', busy: busy, onPressed: _submit),
    child: Column(
      children: [
        const SizedBox(height: Space.x2),
        FormError(error),
        TextField(
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: '名稱'),
        ),
        const SizedBox(height: Space.x4),
        TextField(
          controller: _description,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: '介紹（選填）'),
        ),
      ],
    ),
  );
}

class _JoinSheet extends StatefulWidget {
  const _JoinSheet();

  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> with _SubmitForm {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => error = '請輸入群組代碼');
      return;
    }
    submit((groups) => groups.join(code), '已加入群組');
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '加入群組',
    footer: SubmitButton(label: '加入', busy: busy, onPressed: _submit),
    child: Column(
      children: [
        const SizedBox(height: Space.x2),
        FormError(error),
        TextField(
          controller: _code,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(labelText: '群組代碼', helperText: '6 碼英文與數字，向群組成員索取'),
        ),
      ],
    ),
  );
}
