import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/social_repository.dart';
import '../../data/work_repository.dart';
import '../../models/work.dart';

Future<void> showShareSheet(BuildContext context, LiteraryWork work) =>
    showAppSheet<void>(context, builder: (_) => _ShareSheet(work));

class _Recipient {
  const _Recipient(this.id, this.name, [this.note]);

  final int id;
  final String name;
  final String? note;
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet(this.work);

  final LiteraryWork work;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _recipients = <ShareTarget, Future<List<_Recipient>>>{};
  final _selected = {for (final target in ShareTarget.values) target: <int>{}};
  ShareTarget _target = ShareTarget.friend;
  bool _busy = false;
  String? _error;

  Future<List<_Recipient>> _load(ShareTarget target) => switch (target) {
    ShareTarget.friend => context.read<FriendRepository>().friends().then(
      (friends) => [for (final friend in friends) _Recipient(friend.friendId, friend.nickname)],
    ),
    ShareTarget.group => context.read<GroupRepository>().list().then(
      (groups) => [
        for (final group in groups) _Recipient(group.id, group.name, '${group.memberCount} 人'),
      ],
    ),
  };

  Future<void> _send() async {
    final ids = _selected[_target]!.toList();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<WorkRepository>().share(widget.work.id, _target, ids);
      if (!mounted) return;
      final host = Navigator.of(context).context;
      final summary = _target == ShareTarget.friend ? '${ids.length} 位好友' : '${ids.length} 個群組';
      Navigator.pop(context);
      if (host.mounted) host.notify('已分享給 $summary');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ApiException.describe(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected[_target]!;
    return SheetFrame(
      title: '分享「${widget.work.title}」',
      footer: SubmitButton(
        label: selected.isEmpty ? '選擇要分享的對象' : '分享（${selected.length}）',
        busy: _busy,
        onPressed: selected.isEmpty ? null : _send,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormError(_error),
          SegmentedButton<ShareTarget>(
            segments: const [
              ButtonSegment(value: ShareTarget.friend, label: Text('好友')),
              ButtonSegment(value: ShareTarget.group, label: Text('群組')),
            ],
            selected: {_target},
            showSelectedIcon: false,
            onSelectionChanged: _busy
                ? null
                : (selection) => setState(() => _target = selection.first),
          ),
          const SizedBox(height: Space.x2),
          FutureBuilder(
            key: ValueKey(_target),
            future: _recipients[_target] ??= _load(_target),
            builder: _list,
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, AsyncSnapshot<List<_Recipient>> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) return const LoadingIndicatorBox();
    if (snapshot.error case final error?) {
      return Notice.error(
        message: ApiException.describe(error),
        onRetry: () => setState(() => _recipients.remove(_target)),
      );
    }
    final recipients = snapshot.requireData;
    if (recipients.isEmpty) {
      return _target == ShareTarget.friend
          ? const Notice(title: '還沒有好友', message: '到「社群」右上角加入好友，就能分享給他們')
          : const Notice(title: '還沒有加入群組', message: '到「社群」右上角建立或加入群組');
    }
    final selected = _selected[_target]!;
    return Column(
      children: [
        for (final recipient in recipients)
          CheckRow(
            value: selected.contains(recipient.id),
            onChanged: _busy
                ? null
                : (value) => setState(
                    () => value ? selected.add(recipient.id) : selected.remove(recipient.id),
                  ),
            leading: Seal(initialOf(recipient.name), size: 36),
            title: Text(
              recipient.name,
              style: context.type.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: recipient.note,
          ),
      ],
    );
  }
}
