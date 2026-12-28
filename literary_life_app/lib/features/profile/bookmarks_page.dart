import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/loadable.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/paged_view.dart';
import '../../core/widgets/states.dart';
import '../../data/record_repositories.dart';
import '../../models/records.dart';
import '../../models/work.dart';
import '../community/bookmark_controller.dart';
import '../community/work_tile.dart';

class _FavoriteQuotesController extends PagedController<Quote> {
  _FavoriteQuotesController(this._repository);

  final QuoteRepository _repository;

  @override
  Future<List<Quote>> fetchPage(int skip, int limit) =>
      _repository.favorites(skip: skip, limit: limit);

  Future<void> remove(Quote quote) async {
    await _repository.setFavorite(quote.id, value: false);
    updateItems((items) => items.where((item) => item.id != quote.id).toList());
  }
}

class BookmarksPage extends StatefulWidget {
  const BookmarksPage({super.key});

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  late final _quotes = _FavoriteQuotesController(context.read());

  @override
  void dispose() {
    _quotes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('收藏'),
        bottom: const TabBar(
          tabs: [
            Tab(text: '作品'),
            Tab(text: '句子'),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          PagedView<LiteraryWork>(
            controller: context.read<BookmarkController>(),
            empty: const Notice(title: '還沒有收藏的作品', message: '讀到喜歡的，按一下書籤就會留在這裡'),
            itemBuilder: (context, work, _) => WorkTile(work),
          ),
          PagedView<Quote>(
            controller: _quotes,
            empty: const Notice(title: '還沒有收藏的句子', message: '首頁的每日一句可以收藏'),
            itemBuilder: (context, quote, _) => _QuoteTile(
              quote,
              onRemove: () async {
                try {
                  await _quotes.remove(quote);
                } catch (error) {
                  if (context.mounted) context.notifyError(error);
                }
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _QuoteTile extends StatelessWidget {
  const _QuoteTile(this.quote, {required this.onRemove});

  final Quote quote;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.x4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(quote.content, style: context.type.reading),
              const SizedBox(height: Space.x1),
              Text('${quote.author}${quote.source}', style: context.type.caption),
            ],
          ),
        ),
        FlushRight(
          dy: -Space.x2,
          child: IconButton(
            onPressed: onRemove,
            tooltip: '取消收藏',
            color: context.colors.goldInk,
            icon: const Icon(Icons.bookmark),
          ),
        ),
      ],
    ),
  );
}
