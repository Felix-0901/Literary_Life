import '../../core/loadable.dart';
import '../../data/work_repository.dart';
import '../../models/work.dart';

/// 收藏的作品。
///
/// 同一篇作品會同時出現在動態、群組與文章頁；這裡記下這次使用期間的變更，
/// 各處顯示的收藏狀態才會一致，不需要重新載入每個清單。
class BookmarkController extends PagedController<LiteraryWork> {
  BookmarkController(this._repository);

  final WorkRepository _repository;
  final _changes = <int, bool>{};

  @override
  Future<List<LiteraryWork>> fetchPage(int skip, int limit) =>
      _repository.bookmarked(skip: skip, limit: limit);

  bool isBookmarked(LiteraryWork work) => _changes[work.id] ?? work.isBookmarked;

  /// 先更新畫面再送出，失敗時還原並拋出錯誤。
  Future<void> toggle(LiteraryWork work) async {
    final before = isBookmarked(work);
    _changes[work.id] = !before;
    notifyListeners();
    try {
      await _repository.setBookmarked(work.id, value: !before);
    } catch (_) {
      _changes[work.id] = before;
      notifyListeners();
      rethrow;
    }
    if (hasLoaded) await refresh();
  }
}
