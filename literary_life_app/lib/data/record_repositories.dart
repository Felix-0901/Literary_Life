import '../core/api/api_client.dart';
import '../core/api/api_exception.dart';
import '../models/records.dart';

class InspirationFilter {
  const InspirationFilter({
    this.keyword = '',
    this.location = '',
    this.feeling = '',
    this.subject = '',
    this.tag = '',
  });

  final String keyword;
  final String location;
  final String feeling;
  final String subject;
  final String tag;

  int get detailCount => [location, feeling, subject, tag].where((text) => text.isNotEmpty).length;
  bool get isEmpty => keyword.isEmpty && detailCount == 0;

  InspirationFilter withKeyword(String value) => InspirationFilter(
    keyword: value,
    location: location,
    feeling: feeling,
    subject: subject,
    tag: tag,
  );
}

class InspirationRepository {
  const InspirationRepository(this._api);

  final ApiClient _api;

  Future<List<Inspiration>> list({
    InspirationFilter filter = const InspirationFilter(),
    int? cycleId,
    int skip = 0,
    int limit = 20,
  }) async {
    final rows = await _api.getList(
      '/inspirations/',
      query: {
        'keyword': filter.keyword,
        'location': filter.location,
        'feeling': filter.feeling,
        'object_or_event': filter.subject,
        'keywords': filter.tag,
        'cycle_id': cycleId,
        'skip': skip,
        'limit': limit,
      },
    );
    return rows.map(Inspiration.fromJson).toList();
  }

  Future<Inspiration> create(InspirationDraft draft, {int? cycleId}) async => Inspiration.fromJson(
    await _api.post('/inspirations/', body: {...draft.toJson(), 'cycle_id': cycleId}),
  );

  Future<Inspiration> update(int id, InspirationDraft draft) async =>
      Inspiration.fromJson(await _api.put('/inspirations/$id', body: draft.toJson()));

  Future<void> delete(int id) => _api.delete('/inspirations/$id');
}

class CycleRepository {
  const CycleRepository(this._api);

  final ApiClient _api;

  Future<List<WritingCycle>> list() async =>
      (await _api.getList('/cycles/')).map(WritingCycle.fromJson).toList();

  Future<WritingCycle> start(int days) async =>
      WritingCycle.fromJson(await _api.post('/cycles/', body: {'cycle_type': days}));

  Future<void> end(int id) => _api.put('/cycles/$id/end');
}

class QuoteRepository {
  const QuoteRepository(this._api);

  final ApiClient _api;

  Future<Quote> daily() async => Quote.fromJson(await _api.getObject('/quotes/daily'));

  Future<Quote> another({required int exclude}) async =>
      Quote.fromJson(await _api.getObject('/quotes/random', query: {'exclude': exclude}));

  Future<List<Quote>> favorites({int skip = 0, int limit = 20}) async {
    final rows = await _api.getList('/quotes/favorites', query: {'skip': skip, 'limit': limit});
    return rows.map(Quote.fromJson).toList();
  }

  Future<void> setFavorite(int id, {required bool value}) =>
      value ? _api.put('/quotes/$id/favorite') : _api.delete('/quotes/$id/favorite');
}

class NotificationRepository {
  const NotificationRepository(this._api);

  final ApiClient _api;

  Future<List<AppNotification>> list({int skip = 0, int limit = 20}) async {
    final rows = await _api.getList('/notifications/', query: {'skip': skip, 'limit': limit});
    return rows.map(AppNotification.fromJson).toList();
  }

  Future<int> unreadCount() async =>
      (await _api.getObject('/notifications/unread-count'))['unread'] as int;

  Future<void> markRead(int id) => _api.put('/notifications/$id/read');

  Future<void> markAllRead() => _api.put('/notifications/read-all');
}

class SystemRepository {
  const SystemRepository(this._api);

  final ApiClient _api;

  Future<Announcement?> activeAnnouncement() async {
    try {
      return Announcement.fromJson(await _api.getObject('/announcements/active'));
    } on ApiException {
      return null;
    }
  }

  /// 維護中回傳說明文字；沒有維護時為 null。
  Future<String?> maintenanceMessage() async {
    final data = await _api.getObject('/maintenance/active');
    if (data['is_active'] != true) return null;
    final message = (data['message'] as String? ?? '').trim();
    return message.isEmpty ? '服務維護中，請稍後再試' : message;
  }
}
