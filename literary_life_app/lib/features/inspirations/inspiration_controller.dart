import '../../core/api/api_exception.dart';
import '../../core/loadable.dart';
import '../../data/record_repositories.dart';
import '../../models/records.dart';

class InspirationController extends PagedController<Inspiration> {
  InspirationController(this._repository);

  static const _recentLimit = 4;

  final InspirationRepository _repository;
  InspirationFilter _filter = const InspirationFilter();
  List<Inspiration> _recent = const [];
  bool _recentLoaded = false;
  String? _recentError;

  InspirationFilter get filter => _filter;

  /// 首頁的「最近的靈感」，不受靈感頁的搜尋條件影響。
  List<Inspiration> get recent => _recent;
  bool get isRecentLoading => !_recentLoaded && _recentError == null;
  String? get recentError => _recentError;

  @override
  Future<List<Inspiration>> fetchPage(int skip, int limit) =>
      _repository.list(filter: _filter, skip: skip, limit: limit);

  Future<void> applyFilter(InspirationFilter filter) {
    _filter = filter;
    return reset();
  }

  Future<void> loadRecent() async {
    try {
      _recent = await _repository.list(limit: _recentLimit);
      _recentLoaded = true;
      _recentError = null;
    } on ApiException catch (error) {
      if (!_recentLoaded) _recentError = error.message;
    }
    notifyListeners();
  }

  Future<void> create(InspirationDraft draft, {int? cycleId}) async {
    await _repository.create(draft, cycleId: cycleId);
    await _reload();
  }

  Future<void> update(int id, InspirationDraft draft) async {
    await _repository.update(id, draft);
    await _reload();
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    updateItems((items) => items.where((item) => item.id != id).toList());
    await loadRecent();
  }

  /// 清單依發生時間排序，新增或改時間都可能改變順序，因此重新載入。
  Future<void> _reload() => Future.wait([loadRecent(), if (hasLoaded) refresh()]);
}
