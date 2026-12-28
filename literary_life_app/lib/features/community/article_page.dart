import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/format.dart';
import '../../core/theme/appearance_controller.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/states.dart';
import '../../data/work_repository.dart';
import '../../models/records.dart';
import '../../models/work.dart';
import '../auth/auth_controller.dart';
import '../inspirations/inspiration_tile.dart';
import '../writing/editor_page.dart';
import 'share_sheet.dart';
import 'work_tile.dart';

Future<void> openArticle(BuildContext context, LiteraryWork work) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ArticlePage(work)));

class ArticlePage extends StatefulWidget {
  const ArticlePage(this.work, {super.key});

  /// 清單上的版本，用來立即顯示；進入後會重新取得完整內容。
  final LiteraryWork work;

  @override
  State<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends State<ArticlePage> {
  late LiteraryWork _work = widget.work;
  bool _complete = false;
  List<WorkResponse>? _responses;
  String? _responsesError;

  WorkRepository get _repository => context.read<WorkRepository>();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() => Future.wait([_loadWork(), _loadResponses()]);

  Future<void> _loadWork() async {
    try {
      final work = await _repository.get(widget.work.id);
      if (!mounted) return;
      setState(() {
        _work = work;
        _complete = true;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.kind == ApiErrorKind.notFound || error.statusCode == 403) {
        final host = Navigator.of(context).context;
        Navigator.pop(context);
        if (host.mounted) host.notify('這篇作品已經刪除或取消發布');
      }
      // 其他錯誤：畫面上已經有清單帶來的內容，可以繼續閱讀。
    }
  }

  Future<void> _loadResponses() async {
    try {
      final responses = await _repository.responses(widget.work.id);
      if (!mounted) return;
      setState(() {
        _responses = responses;
        _responsesError = null;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _responsesError = error.message);
    }
  }

  Future<void> _respond() async {
    final sent = await showAppSheet<bool>(context, builder: (_) => _ResponseSheet(_work));
    if (sent ?? false) await _loadResponses();
  }

  Future<void> _edit() async {
    await openEditor(context, work: _work);
    if (mounted) await _loadWork();
  }

  @override
  Widget build(BuildContext context) {
    final isMine = context.select<AuthController, bool>((auth) => auth.user?.id == _work.userId);
    final canShare = isMine || _work.isPublished;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (isMine)
            IconButton(
              // 動態帶來的版本不含靈感與週期，拿它去編輯會清掉這些設定。
              onPressed: _complete ? _edit : null,
              tooltip: '編輯',
              icon: const Icon(Icons.edit_outlined),
            ),
          const SizedBox(width: Space.x1),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ContentFrame(
                maxWidth: Measure.reading,
                builder: (context, padding) => CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: padding.copyWith(top: Space.x4),
                      sliver: SliverToBoxAdapter(child: _Article(_work)),
                    ),
                    SliverPadding(
                      padding: padding.copyWith(top: Space.x10, bottom: Space.x8),
                      sliver: _Responses(
                        responses: _responses,
                        error: _responsesError,
                        onRetry: _loadResponses,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _ActionBar(
            work: _work,
            onRespond: _respond,
            onShare: canShare ? () => showShareSheet(context, _work) : null,
          ),
        ],
      ),
    );
  }
}

class _Article extends StatelessWidget {
  const _Article(this.work);

  final LiteraryWork work;

  @override
  Widget build(BuildContext context) {
    final scale = context.select<AppearanceController, double>((value) => value.readingScale);
    final reading = context.type.reading;
    final start = work.completedCycleStart;
    final end = work.completedCycleEnd;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(work.genre, style: context.type.kicker),
        const SizedBox(height: Space.x2),
        Semantics(header: true, child: SelectableText(work.title, style: context.type.display)),
        const SizedBox(height: Space.x4),
        Row(
          children: [
            Seal(initialOf(work.authorNickname), size: 32),
            const SizedBox(width: Space.x3),
            Expanded(
              child: Text(
                work.authorNickname,
                style: context.type.captionStrong,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(formatDate(work.createdAt), style: context.type.caption),
          ],
        ),
        const SizedBox(height: Space.x5),
        const Divider(),
        const SizedBox(height: Space.x6),
        SelectableText(
          work.content.trimRight(),
          style: reading.copyWith(fontSize: reading.fontSize! * scale),
        ),
        const SizedBox(height: Space.x8),
        if (work.hashtags.isNotEmpty)
          Wrap(
            spacing: Space.x4,
            runSpacing: Space.x1,
            children: [
              for (final tag in work.hashtags)
                Text(
                  '#$tag',
                  style: context.type.captionStrong.copyWith(color: context.colors.goldInk),
                ),
            ],
          ),
        if (start != null && end != null) ...[
          const SizedBox(height: Space.x3),
          Text('${formatRange(start, end)} 創作週期', style: context.type.caption),
        ],
        if (work.inspirationIds.isNotEmpty) ...[
          const SizedBox(height: Space.x4),
          const Divider(),
          OptionRow(
            icon: Icons.auto_awesome_outlined,
            title: '這篇作品的靈感',
            subtitle: '${work.inspirationIds.length} 筆',
            onTap: () =>
                showAppSheet<void>(context, builder: (_) => _InspirationSourceSheet(work.id)),
          ),
          const Divider(),
        ],
      ],
    );
  }
}

class _InspirationSourceSheet extends StatefulWidget {
  const _InspirationSourceSheet(this.workId);

  final int workId;

  @override
  State<_InspirationSourceSheet> createState() => _InspirationSourceSheetState();
}

class _InspirationSourceSheetState extends State<_InspirationSourceSheet> {
  late Future<List<Inspiration>> _items = _load();

  Future<List<Inspiration>> _load() => context.read<WorkRepository>().inspirations(widget.workId);

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '這篇作品的靈感',
    child: FutureBuilder(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const LoadingIndicatorBox();
        if (snapshot.error case final error?) {
          return Notice.error(
            message: ApiException.describe(error),
            onRetry: () => setState(() => _items = _load()),
          );
        }
        final items = snapshot.requireData;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, item) in items.indexed) ...[
              if (index > 0) const Divider(),
              InspirationTile(item, showDate: true),
            ],
          ],
        );
      },
    ),
  );
}

class _Responses extends StatelessWidget {
  const _Responses({required this.responses, required this.error, required this.onRetry});

  final List<WorkResponse>? responses;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final responses = this.responses;
    if (responses == null) {
      return SliverToBoxAdapter(
        child: error == null
            ? const LoadingIndicatorBox()
            : Notice.error(message: error!, onRetry: onRetry),
      );
    }
    return SliverList.list(
      children: [
        SectionHeader(responses.isEmpty ? '回應' : '回應 ${responses.length}'),
        const Divider(),
        if (responses.isEmpty) const Notice(title: '還沒有回應', message: '讀完有什麼感覺？留一句話給作者'),
        for (final (index, response) in responses.indexed) ...[
          if (index > 0) const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.x4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Seal(initialOf(response.authorNickname), size: 32),
                const SizedBox(width: Space.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              response.authorNickname,
                              style: context.type.captionStrong,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(formatRelative(response.createdAt), style: context.type.caption),
                        ],
                      ),
                      const SizedBox(height: Space.x1),
                      SelectableText(response.content, style: context.type.body),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// 固定在底部的操作列；在版面中佔有自己的高度，不會蓋住內文。
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.work, required this.onRespond, required this.onShare});

  final LiteraryWork work;
  final VoidCallback onRespond;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.colors.rule)),
    ),
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          // 加上自己的左右留白後，輸入框與內文欄位的左右緣對齊。
          constraints: const BoxConstraints(maxWidth: Measure.reading + Space.x5 * 2),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.x5, Space.x2, Space.x2, Space.x2),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onRespond,
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      backgroundColor: context.colors.surface,
                      foregroundColor: context.colors.inkFaint,
                      textStyle: context.type.body,
                      padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                    ),
                    child: const Text('寫下你的回應'),
                  ),
                ),
                const SizedBox(width: Space.x1),
                BookmarkButton(work),
                if (onShare != null)
                  IconButton(
                    onPressed: onShare,
                    tooltip: '分享給好友或群組',
                    color: context.colors.inkFaint,
                    icon: const Icon(Icons.ios_share),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ResponseSheet extends StatefulWidget {
  const _ResponseSheet(this.work);

  final LiteraryWork work;

  @override
  State<_ResponseSheet> createState() => _ResponseSheetState();
}

class _ResponseSheetState extends State<_ResponseSheet> {
  final _content = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = _content.text.trim();
    if (content.isEmpty) {
      setState(() => _error = '回應還是空的');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<WorkRepository>().respond(widget.work.id, content);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ApiException.describe(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: '回應「${widget.work.title}」',
    footer: SubmitButton(label: '送出', busy: _busy, onPressed: _send),
    child: Column(
      children: [
        FormError(_error),
        TextField(
          controller: _content,
          autofocus: true,
          minLines: 4,
          maxLines: 10,
          maxLength: 5000,
          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
          decoration: const InputDecoration(hintText: '哪一句留在你心裡？'),
        ),
      ],
    ),
  );
}
