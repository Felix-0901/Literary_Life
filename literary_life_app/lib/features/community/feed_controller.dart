import '../../core/loadable.dart';
import '../../data/work_repository.dart';
import '../../models/work.dart';

class FeedController extends PagedController<LiteraryWork> {
  FeedController(this._repository);

  final WorkRepository _repository;
  WorkType _type = WorkType.literary;

  WorkType get type => _type;

  @override
  Future<List<LiteraryWork>> fetchPage(int skip, int limit) =>
      _repository.feed(_type, skip: skip, limit: limit);

  Future<void> selectType(WorkType type) async {
    if (type == _type) return;
    _type = type;
    await reset();
  }

  void refreshIfLoaded() {
    if (hasLoaded) refresh();
  }
}
