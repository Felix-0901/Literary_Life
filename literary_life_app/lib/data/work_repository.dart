import '../core/api/api_client.dart';
import '../models/records.dart';
import '../models/work.dart';

enum ShareTarget { friend, group }

class WorkRepository {
  const WorkRepository(this._api);

  final ApiClient _api;

  Future<List<LiteraryWork>> mine({bool? published, int skip = 0, int limit = 20}) =>
      _works('/works/', skip, limit, {'is_published': published});

  Future<List<LiteraryWork>> bookmarked({int skip = 0, int limit = 20}) =>
      _works('/works/bookmarks', skip, limit);

  Future<List<LiteraryWork>> ofGroup(int groupId, {int skip = 0, int limit = 20}) =>
      _works('/groups/$groupId/works', skip, limit);

  Future<List<LiteraryWork>> _works(
    String path,
    int skip,
    int limit, [
    Map<String, Object?> query = const {},
  ]) async {
    final rows = await _api.getList(path, query: {...query, 'skip': skip, 'limit': limit});
    return rows.map(LiteraryWork.fromJson).toList();
  }

  Future<List<LiteraryWork>> feed(WorkType type, {int skip = 0, int limit = 20}) async {
    final rows = await _api.getList(
      '/shares/feed',
      query: {'work_type': type.name, 'skip': skip, 'limit': limit},
    );
    return rows.map(LiteraryWork.fromFeed).toList();
  }

  Future<LiteraryWork> get(int id) async =>
      LiteraryWork.fromJson(await _api.getObject('/works/$id'));

  Future<LiteraryWork> create(WorkDraft draft, {int? cycleId}) async => LiteraryWork.fromJson(
    await _api.post('/works/', body: {...draft.toJson(), 'cycle_id': cycleId}),
  );

  Future<LiteraryWork> update(int id, WorkDraft draft) async =>
      LiteraryWork.fromJson(await _api.put('/works/$id', body: draft.toJson()));

  Future<LiteraryWork> setPublished(int id, {required bool value}) async =>
      LiteraryWork.fromJson(await _api.post('/works/$id/${value ? 'publish' : 'unpublish'}'));

  Future<void> delete(int id) => _api.delete('/works/$id');

  Future<void> setBookmarked(int id, {required bool value}) =>
      value ? _api.put('/works/$id/bookmark') : _api.delete('/works/$id/bookmark');

  Future<void> share(int workId, ShareTarget target, List<int> ids) => _api.post(
    '/shares/',
    body: {'work_id': workId, 'target_type': target.name, 'target_ids': ids},
  );

  Future<List<Inspiration>> inspirations(int workId) async =>
      (await _api.getList('/works/$workId/inspirations')).map(Inspiration.fromJson).toList();

  Future<List<WorkResponse>> responses(int workId) async =>
      (await _api.getList('/responses/work/$workId')).map(WorkResponse.fromJson).toList();

  Future<WorkResponse> respond(int workId, String content) async => WorkResponse.fromJson(
    await _api.post('/responses/', body: {'work_id': workId, 'content': content}),
  );
}
