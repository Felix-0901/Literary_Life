import '../../core/loadable.dart';
import '../../data/work_repository.dart';
import '../../models/work.dart';

enum WorkFilter {
  all('全部', null),
  drafts('草稿', false),
  published('已發布', true);

  const WorkFilter(this.label, this.isPublished);

  final String label;

  /// 傳給後端的條件；null 表示不限。
  final bool? isPublished;
}

class MyWorksController extends PagedController<LiteraryWork> {
  MyWorksController(this._repository);

  final WorkRepository _repository;
  WorkFilter _filter = WorkFilter.all;

  WorkFilter get filter => _filter;

  @override
  Future<List<LiteraryWork>> fetchPage(int skip, int limit) =>
      _repository.mine(published: _filter.isPublished, skip: skip, limit: limit);

  Future<void> selectFilter(WorkFilter filter) async {
    if (filter == _filter) return;
    _filter = filter;
    await reset();
  }

  void refreshIfLoaded() {
    if (hasLoaded) refresh();
  }
}
