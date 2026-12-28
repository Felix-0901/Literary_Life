import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/states.dart';
import '../../data/social_repository.dart';
import '../../models/social.dart';
import '../auth/auth_controller.dart';

/// 好友與邀請在同一頁：邀請在上、搜尋在中間、好友清單在下。
class FriendsPage extends StatefulWidget {
  const FriendsPage({this.showRequests = false, super.key});

  /// 從邀請通知進入時，不自動聚焦搜尋欄。
  final bool showRequests;

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final _search = TextEditingController();
  List<Friend>? _friends;
  List<Friend> _pending = const [];
  List<UserSearchResult>? _results;
  String? _error;
  bool _searching = false;
  int _searchVersion = 0;

  FriendRepository get _repository => context.read<FriendRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (friends, pending) = await (_repository.friends(), _repository.pending()).wait;
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _pending = pending;
        _error = null;
      });
    } on ParallelWaitError<(List<Friend>?, List<Friend>?), (AsyncError?, AsyncError?)> catch (
      error
    ) {
      final reason = (error.errors.$1 ?? error.errors.$2)!.error;
      if (mounted) setState(() => _error = ApiException.describe(reason));
    }
  }

  Future<void> _runSearch() async {
    final text = _search.text.trim();
    final version = ++_searchVersion;
    if (text.isEmpty) {
      setState(() => _results = null);
      return;
    }
    setState(() => _searching = true);
    try {
      final results = await _repository.search(text);
      if (mounted && version == _searchVersion) setState(() => _results = results);
    } catch (error) {
      if (mounted) context.notifyError(error);
    } finally {
      if (mounted && version == _searchVersion) setState(() => _searching = false);
    }
  }

  Future<void> _act(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) context.notify(done);
    } catch (error) {
      if (mounted) context.notifyError(error);
    }
    if (!mounted) return;
    await Future.wait([_load(), if (_results != null) _runSearch()]);
  }

  Future<void> _remove(Friend friend) async {
    final confirmed = await confirm(
      context,
      title: '解除與 ${friend.nickname} 的好友關係？',
      message: '之前分享給彼此的作品仍然看得到。',
      confirmLabel: '解除',
      destructive: true,
    );
    if (confirmed) await _act(() => _repository.remove(friend.id), '已解除好友');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('好友')),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ContentFrame(
        builder: (context, padding) => ListView(
          padding: padding.copyWith(top: Space.x4, bottom: Space.x8),
          children: [
            if (_pending.isNotEmpty) ...[
              SectionHeader('好友邀請 ${_pending.length}'),
              const Divider(),
              for (final request in _pending) _request(request),
              const SizedBox(height: Space.x6),
            ],
            TextField(
              controller: _search,
              onSubmitted: (_) => _runSearch(),
              onChanged: (text) {
                if (text.isEmpty) _runSearch();
              },
              textInputAction: TextInputAction.search,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: '搜尋暱稱、編號或電子郵件',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: IconButton(
                  onPressed: _runSearch,
                  tooltip: '搜尋',
                  icon: const Icon(Icons.arrow_forward, size: 20),
                ),
              ),
            ),
            const SizedBox(height: Space.x4),
            if (_searching)
              const LoadingIndicatorBox()
            else if (_results case final results?) ...[
              const SectionHeader('搜尋結果'),
              const Divider(),
              if (results.isEmpty) const Notice(title: '找不到這個人', message: '確認編號或暱稱是否正確'),
              for (final result in results) _result(result),
            ] else
              ..._friendList(context),
          ],
        ),
      ),
    ),
  );

  List<Widget> _friendList(BuildContext context) {
    final friends = _friends;
    if (friends == null) {
      return [
        if (_error case final error?)
          Notice.error(message: error, onRetry: _load)
        else
          const LoadingIndicatorBox(),
      ];
    }
    final code = context.read<AuthController>().user?.userCode ?? '';
    return [
      SectionHeader(friends.isEmpty ? '好友' : '好友 ${friends.length}'),
      const Divider(),
      if (friends.isEmpty) Notice(title: '還沒有好友', message: '把你的編號 #$code 告訴朋友，\n或在上方搜尋他們'),
      for (final friend in friends)
        _Person(
          name: friend.nickname,
          trailing: FlushRight(
            child: PopupMenuButton<VoidCallback>(
              tooltip: '更多',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(value: () => _remove(friend), child: const Text('解除好友')),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _request(Friend request) => _Person(
    name: request.nickname,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          onPressed: () => _act(() => _repository.remove(request.id), '已婉拒邀請'),
          style: TextButton.styleFrom(foregroundColor: context.colors.inkMuted),
          child: const Text('婉拒'),
        ),
        FilledButton(
          onPressed: () => _act(() => _repository.accept(request.id), '你們成為好友了'),
          child: const Text('接受'),
        ),
      ],
    ),
  );

  Widget _result(UserSearchResult result) => _Person(
    name: result.nickname,
    note: result.bio.isEmpty ? '#${result.userCode}' : '#${result.userCode}　${result.bio}',
    trailing: switch (result.relationship) {
      Relationship.none => OutlinedButton(
        onPressed: () => _act(() => _repository.invite(result.id), '已送出邀請'),
        child: const Text('加好友'),
      ),
      Relationship.requested => Text('已送出邀請', style: context.type.caption),
      Relationship.incoming => Text('等你回覆邀請', style: context.type.caption),
      Relationship.friends => Text('已是好友', style: context.type.caption),
    },
  );
}

class _Person extends StatelessWidget {
  const _Person({required this.name, required this.trailing, this.note});

  final String name;
  final String? note;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 64),
    child: Row(
      children: [
        Seal(initialOf(name)),
        const SizedBox(width: Space.x4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(name, style: context.type.body, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (note != null)
                Text(
                  note!,
                  style: context.type.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        const SizedBox(width: Space.x2),
        trailing,
      ],
    ),
  );
}
