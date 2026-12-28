import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/loadable.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/social_repository.dart';
import '../../data/work_repository.dart';
import '../../models/social.dart';
import '../../models/work.dart';
import '../auth/auth_controller.dart';
import '../community/work_tile.dart';

class _GroupWorksController extends PagedController<LiteraryWork> {
  _GroupWorksController(this._repository, this._groupId);

  final WorkRepository _repository;
  final int _groupId;

  @override
  Future<List<LiteraryWork>> fetchPage(int skip, int limit) =>
      _repository.ofGroup(_groupId, skip: skip, limit: limit);
}

/// 群組內分享的作品。退出群組後以 `true` 返回。
class GroupPage extends StatefulWidget {
  const GroupPage(this.group, {super.key});

  final Group group;

  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  late final _controller = _GroupWorksController(context.read(), widget.group.id);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.group.inviteCode));
    if (mounted) context.notify('已複製群組代碼');
  }

  Future<void> _leave() async {
    final confirmed = await confirm(
      context,
      title: '退出「${widget.group.name}」？',
      message: '之後需要群組代碼才能再加入。你已經分享的作品會留在群組。',
      confirmLabel: '退出',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<GroupRepository>().leave(widget.group.id);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) context.notifyError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final isOwner = context.select<AuthController, bool>((auth) => auth.user?.id == group.ownerId);
    return Scaffold(
      appBar: AppBar(
        title: Text(group.name),
        actions: [
          if (isOwner)
            // 保留與返回鍵相同的寬度，標題才會置中。
            const SizedBox(width: minTapTarget)
          else
            PopupMenuButton<VoidCallback>(
              tooltip: '更多',
              onSelected: (action) => action(),
              itemBuilder: (_) => [PopupMenuItem(value: _leave, child: const Text('退出群組'))],
            ),
          const SizedBox(width: Space.x1),
        ],
      ),
      body: PagedView<LiteraryWork>(
        controller: _controller,
        header: Padding(
          padding: const EdgeInsets.only(top: Space.x2, bottom: Space.x3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (group.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x4),
                  child: Text(group.description, style: context.type.bodyMuted),
                ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          showAppSheet<void>(context, builder: (_) => _MembersSheet(group.id)),
                      icon: const Icon(Icons.groups_outlined, size: 20),
                      label: Text('${group.memberCount} 位成員'),
                    ),
                  ),
                  const SizedBox(width: Space.x3),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _copyCode,
                      icon: const Icon(Icons.copy, size: 18),
                      label: Text(group.inviteCode),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        empty: const Notice(title: '還沒有作品', message: '打開任何一篇作品，按「分享」就能放進群組'),
        itemBuilder: (context, work, _) => WorkTile(work),
      ),
    );
  }
}

class _MembersSheet extends StatefulWidget {
  const _MembersSheet(this.groupId);

  final int groupId;

  @override
  State<_MembersSheet> createState() => _MembersSheetState();
}

class _MembersSheetState extends State<_MembersSheet> {
  late Future<List<GroupMember>> _members = _load();

  Future<List<GroupMember>> _load() => context.read<GroupRepository>().members(widget.groupId);

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '成員',
    child: FutureBuilder(
      future: _members,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const LoadingIndicatorBox();
        if (snapshot.error case final error?) {
          return Notice.error(
            message: ApiException.describe(error),
            onRetry: () => setState(() => _members = _load()),
          );
        }
        return Column(
          children: [
            for (final member in snapshot.requireData)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Seal(initialOf(member.nickname), size: 36),
                title: Text(member.nickname, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: member.isOwner ? Text('建立者', style: context.type.caption) : null,
              ),
          ],
        );
      },
    ),
  );
}
