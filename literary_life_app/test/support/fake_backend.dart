import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:literary_life_app/core/api/api_client.dart';
import 'package:literary_life_app/core/api/token_store.dart';
import 'package:literary_life_app/models/user.dart';

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.session]);

  StoredSession? session;

  @override
  Future<StoredSession?> read() async => session;

  @override
  Future<void> write(StoredSession value) async => session = value;

  @override
  Future<void> clear() async => session = null;
}

const testUser = User(id: 1, nickname: '林小滿', email: 'demo@example.com', userCode: '123456');

const signedIn = StoredSession(accessToken: 'access-1', refreshToken: 'refresh-1', user: testUser);

typedef Handler = Object? Function(http.Request request);

/// 以路徑比對的假後端。回傳值會編碼成 JSON；要模擬錯誤時直接回傳 [http.Response]。
class FakeBackend {
  FakeBackend([Map<String, Handler> overrides = const {}])
    : _handlers = {..._defaults, ...overrides};

  final Map<String, Handler> _handlers;
  final requests = <http.Request>[];

  static final _defaults = <String, Handler>{
    'GET /auth/me': (_) => testUser.toJson(),
    'GET /auth/me/stats': (_) => {
      'works': 23,
      'published_works': 2,
      'cycles': 1,
      'inspirations': 41,
      'bookmarks': 3,
    },
    'POST /auth/logout': (_) => {'message': '已登出'},
    'GET /quotes/daily': (_) => {
      'id': 11,
      'content': '行到水窮處，坐看雲起時。',
      'author': '王維',
      'source': '〈終南別業〉',
      'is_favorite': false,
    },
    'GET /quotes/favorites': (_) => [
      {'id': 11, 'content': '行到水窮處，坐看雲起時。', 'author': '王維', 'source': '〈終南別業〉'},
    ],
    'GET /notifications/unread-count': (_) => {'unread': 2},
    'GET /maintenance/active': (_) => {'is_active': false},
    'GET /announcements/active': (_) => errorResponse(404, '目前沒有公告'),
    'GET /cycles/': (_) => [cycleJson()],
    'GET /inspirations/': (_) => [
      inspirationJson(1),
      inspirationJson(2, title: '隔壁座位的人在寫一張很長很長、長到讓人好奇內容的明信片'),
    ],
    'GET /shares/feed': (_) => [feedJson(1), feedJson(2)],
    'GET /works/': (_) => [workJson(1), workJson(2, published: false)],
    'GET /works/bookmarks': (_) => [workJson(1, bookmarked: true)],
    'GET /works/1': (_) => workJson(1),
    'GET /works/1/inspirations': (_) => [inspirationJson(1)],
    'GET /responses/work/1': (_) => [
      {
        'id': 1,
        'content': '數機車那段很好。',
        'author_nickname': '周既明',
        'created_at': '2026-12-27T10:00:00Z',
      },
    ],
    'GET /notifications/': (_) => [
      {
        'id': 1,
        'type': 'response',
        'title': '收到新回應',
        'body': '周既明 回應了你的「雨停之前」',
        'related_work_id': 1,
        'is_read': false,
        'created_at': '2026-12-27T10:00:00Z',
      },
    ],
    'GET /friends/': (_) => [
      {'id': 5, 'friend_id': 2, 'friend_nickname': '周既明'},
    ],
    'GET /friends/pending': (_) => [
      {'id': 6, 'friend_id': 3, 'friend_nickname': '何知夏'},
    ],
    'GET /groups/': (_) => [
      {
        'id': 7,
        'name': '週二夜讀會',
        'description': '每週二交一篇，長短不拘。',
        'invite_code': 'F2WCMP',
        'owner_id': 1,
        'member_count': 3,
        'created_at': '2026-12-01T10:00:00Z',
      },
    ],
    'GET /groups/7/works': (_) => [workJson(1)],
  };

  ApiClient client({StoredSession? session = signedIn}) => ApiClient(
    tokens: MemoryTokenStore(session),
    baseUri: Uri.parse('https://api.test'),
    httpClient: MockClient(_handle),
  );

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    final path = request.url.path.replaceFirst('/api', '');
    final handler = _handlers['${request.method} $path'];
    if (handler == null) return errorResponse(404, '沒有準備 ${request.method} $path');
    final result = handler(request);
    return result is http.Response ? result : jsonResponse(result);
  }

  Iterable<http.Request> sent(String method, String path) =>
      requests.where((request) => request.method == method && request.url.path == '/api$path');

  Map<String, dynamic> lastBody(String method, String path) =>
      jsonDecode(sent(method, path).last.body) as Map<String, dynamic>;
}

http.Response jsonResponse(Object? body, [int status = 200]) => http.Response.bytes(
  body == null ? const [] : utf8.encode(jsonEncode(body)),
  status,
  headers: const {'content-type': 'application/json'},
);

http.Response errorResponse(int status, String detail) => jsonResponse({'detail': detail}, status);

Map<String, dynamic> workJson(
  int id, {
  bool published = true,
  bool bookmarked = false,
  String title = '雨停之前',
  String content = '雨下得很慢。\n\n我站在騎樓底下，把停在對面的機車從頭數到尾。',
  String updatedAt = '2026-12-27T10:00:00Z',
}) => {
  'id': id,
  'user_id': 1,
  'title': title,
  'content': content,
  'work_type': 'literary',
  'genre': '散文',
  'is_published': published,
  'hashtags': '#雨 #台北',
  'author_nickname': '林小滿',
  'response_count': 1,
  'is_bookmarked': bookmarked,
  'completed_cycle_id': null,
  'inspiration_ids': [1],
  'created_at': '2026-12-26T10:00:00Z',
  'updated_at': updatedAt,
};

Map<String, dynamic> feedJson(int workId, {bool bookmarked = false}) => {
  'id': workId * 10,
  'work_id': workId,
  'target_type': 'public',
  'work_title': workId == 1 ? '雨停之前' : '採買清單',
  'work_content': '青蔥一把\n雞蛋半打\n一顆不要太甜的橘子',
  'work_genre': workId == 1 ? '散文' : '新詩',
  'work_type': 'literary',
  'work_hashtags': '',
  'work_is_published': true,
  'author_id': workId,
  'author_nickname': '周既明',
  'response_count': 0,
  'is_bookmarked': bookmarked,
  'created_at': '2026-12-27T10:00:00Z',
};

Map<String, dynamic> inspirationJson(int id, {String title = '騎樓下的雨'}) => {
  'id': id,
  'user_id': 1,
  'cycle_id': 1,
  'event_time': '2026-12-2${id}T04:00:00Z',
  'object_or_event': title,
  'detail_text': '沒帶傘，站在騎樓數對面的機車。',
  'location': '中山北路',
  'feeling': '不想走',
  'keywords': '雨 騎樓',
};

Map<String, dynamic> cycleJson({bool active = true}) => {
  'id': 1,
  'cycle_type': 7,
  'start_date': '2026-12-25',
  'end_date': '2027-01-01',
  'status': active ? 'active' : 'completed',
};
