import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:literary_life_app/app/version.dart';
import 'package:literary_life_app/core/format.dart';
import 'package:literary_life_app/core/loadable.dart';
import 'package:literary_life_app/core/widgets/vertical_verse.dart';
import 'package:literary_life_app/data/work_repository.dart';
import 'package:literary_life_app/features/community/bookmark_controller.dart';
import 'package:literary_life_app/features/writing/draft_store.dart';
import 'package:literary_life_app/features/writing/editor_controller.dart';
import 'package:literary_life_app/models/records.dart';
import 'package:literary_life_app/models/work.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

class _Pages extends PagedController<int> {
  _Pages(this._fetch) : super(pageSize: 2);

  final Future<List<int>> Function(int skip) _fetch;

  @override
  Future<List<int>> fetchPage(int skip, int limit) => _fetch(skip);
}

Future<DraftStore> draftStore({int userId = 1}) async =>
    DraftStore(await SharedPreferences.getInstance(), userId: userId);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('版本號與 pubspec.yaml 一致', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+'));
  });

  group('格式', () {
    test('相對時間', () {
      final now = DateTime(2026, 12, 28, 9);
      expect(formatRelative(DateTime(2026, 12, 28, 8, 59, 40), now: now), '剛剛');
      expect(formatRelative(DateTime(2026, 12, 28, 8, 15), now: now), '45 分鐘前');
      expect(formatRelative(DateTime(2026, 12, 28, 1), now: now), '8 小時前');
      expect(formatRelative(DateTime(2026, 12, 27, 23), now: now), '昨天');
      expect(formatRelative(DateTime(2026, 12, 25, 23), now: now), '3 天前');
      expect(formatRelative(DateTime(2026, 11, 3), now: now), '11 月 3 日');
      expect(formatRelative(DateTime(2025, 12, 28), now: now), '2025.12.28');
    });

    test('字數不計空白，表情符號算一個字', () {
      expect(countCharacters('雨 停了。\n👨‍👩‍👧'), 5);
    });

    test('頭像取第一個完整字元', () {
      expect(initialOf('👨‍👩‍👧 一家'), '👨‍👩‍👧');
      expect(initialOf('  '), '拾');
    });

    test('後端的 UTC 時間轉成裝置時區', () {
      final parsed = Inspiration.fromJson(inspirationJson(1)).eventTime;
      expect(parsed.isUtc, isFalse);
      expect(parsed.toUtc(), DateTime.utc(2026, 12, 21, 4));
    });

    test('週期剩餘天數以日期計算', () {
      final cycle = WritingCycle.fromJson(cycleJson());
      expect(cycle.daysRemaining(DateTime(2026, 12, 25, 23, 59)), 7);
      expect(cycle.daysRemaining(DateTime(2026, 12, 31, 0, 1)), 1);
      expect(cycle.daysRemaining(DateTime(2027, 2)), 0);
      expect(cycle.daysElapsed(DateTime(2026, 12, 28)), 3);
    });

    test('直排依標點斷句，長句平均分配', () {
      expect(VerticalVerse.columnsOf('行到水窮處，坐看雲起時。', 8), ['行到水窮處', '坐看雲起時']);
      expect(VerticalVerse.columnsOf('世事洞明皆學問人情', 8), ['世事洞明皆', '學問人情']);
    });

    test('標籤與摘要', () {
      expect(parseHashtags('#雨 台北、台北 ## C#'), ['雨', '台北', 'C#']);
      expect(LiteraryWork.fromFeed(feedJson(2)).excerpt, '青蔥一把／雞蛋半打／一顆不要太甜的橘子');
    });
  });

  group('分頁清單', () {
    test('載入更多到沒有下一頁為止', () async {
      final data = [1, 2, 3];
      final pages = _Pages((skip) async => data.skip(skip).take(2).toList());
      await pages.refresh();
      expect(pages.items, [1, 2]);
      expect(pages.hasMore, isTrue);
      await pages.loadMore();
      expect(pages.items, [1, 2, 3]);
      expect(pages.hasMore, isFalse);
      await pages.loadMore();
      expect(pages.items, [1, 2, 3]);
    });

    test('較慢回來的舊請求不會蓋掉新的結果', () async {
      final requests = <Completer<List<int>>>[];
      final pages = _Pages((_) => (requests..add(Completer())).last.future);
      final first = pages.refresh();
      final second = pages.refresh();
      requests[1].complete([2]);
      await second;
      requests[0].complete([1]);
      await first;
      expect(pages.items, [2]);
    });

    test('重新整理失敗時保留原本的內容', () async {
      var fail = false;
      final pages = _Pages((_) async => fail ? throw Exception('x') : [1]);
      await pages.refresh();
      fail = true;
      await pages.refresh();
      expect(pages.items, [1]);
      expect(pages.error, isNotNull);
    });

    test('關閉後才完成的請求不會出錯', () async {
      final request = Completer<List<int>>();
      final pages = _Pages((_) => request.future);
      final loading = pages.refresh();
      pages.dispose();
      request.complete([1]);
      await loading;
    });
  });

  group('草稿', () {
    test('每個帳號與每篇作品各自獨立', () async {
      final mine = await draftStore();
      final other = await draftStore(userId: 2);
      await mine.write(null, const WorkDraft(title: '新的 ', content: '內文'));
      await mine.write(3, const WorkDraft(title: '舊的'));
      expect(mine.read(null)!.draft.title, '新的 ', reason: '輸入到一半的空白也要保留');
      expect(mine.read(3)!.draft.title, '舊的');
      expect(other.read(null), isNull);
    });

    Future<EditorController> editor(FakeBackend backend, {LiteraryWork? work}) async {
      final api = backend.client();
      await api.restoreSession();
      return EditorController(
        works: WorkRepository(api),
        drafts: await draftStore(),
        work: work,
        cycleId: 9,
        autosaveDelay: Duration.zero,
      );
    }

    test('沒有送出的文字重新開啟後還在', () async {
      final first = await editor(FakeBackend());
      first.title.text = '樓下的貓';
      first.content.text = '牠在機車坐墊上睡覺。';
      await first.stash();
      first.dispose();

      final second = await editor(FakeBackend());
      expect(second.wasRestored, isTrue);
      expect(second.draft.content, '牠在機車坐墊上睡覺。');
      await second.discardChanges();
      expect(second.draft.isBlank, isTrue);
      expect((await draftStore()).read(null), isNull);
    });

    test('其他裝置存過更新的版本時，不還原舊的暫存', () async {
      final store = await draftStore();
      await store.write(1, const WorkDraft(title: '舊暫存'), now: DateTime.utc(2026, 12, 20));
      final work = LiteraryWork.fromJson(workJson(1));
      final controller = await editor(FakeBackend(), work: work);
      expect(controller.wasRestored, isFalse);
      expect(controller.title.text, '雨停之前');
    });

    test('發布失敗後重試，不會重複建立作品', () async {
      var publishAttempts = 0;
      final backend = FakeBackend({
        'POST /works/': (_) =>
            jsonResponse(workJson(5, published: false, title: '貓', content: '睡覺'), 201),
        'PUT /works/5': (_) => workJson(5, published: false, title: '貓', content: '睡覺'),
        'POST /works/5/publish': (_) => ++publishAttempts == 1
            ? errorResponse(500, '伺服器發生錯誤')
            : workJson(5, title: '貓', content: '睡覺'),
      });
      final controller = await editor(backend);
      controller.title.text = '貓';
      controller.content.text = '睡覺';
      await expectLater(controller.publish(), throwsA(anything));
      expect(controller.work!.id, 5);
      await controller.publish();
      expect(controller.isPublished, isTrue);
      expect(backend.sent('POST', '/works/'), hasLength(1));
      expect(backend.lastBody('POST', '/works/')['cycle_id'], 9);
    });

    test('套用 AI 結果後可以復原', () async {
      final controller = await editor(FakeBackend());
      controller.title.text = '原本的標題';
      controller.content.text = '原本的內文';
      final undo = controller.replaceText(title: '新標題', content: '新內文');
      expect(controller.draft.content, '新內文');
      undo();
      expect((controller.title.text, controller.content.text), ('原本的標題', '原本的內文'));
    });
  });

  test('收藏失敗時還原狀態', () async {
    final backend = FakeBackend({'PUT /works/1/bookmark': (_) => errorResponse(500, '失敗')});
    final api = backend.client();
    await api.restoreSession();
    final controller = BookmarkController(WorkRepository(api));
    final work = LiteraryWork.fromFeed(feedJson(1));
    final toggling = controller.toggle(work);
    expect(controller.isBookmarked(work), isTrue, reason: '畫面應立即反應');
    await expectLater(toggling, throwsA(anything));
    expect(controller.isBookmarked(work), isFalse);
  });
}
