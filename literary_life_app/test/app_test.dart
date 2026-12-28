import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:literary_life_app/core/api/token_store.dart';
import 'package:literary_life_app/features/auth/auth_page.dart';
import 'package:literary_life_app/features/inspirations/voice_recorder.dart';
import 'package:literary_life_app/features/inspirations/voice_sheet.dart';
import 'package:literary_life_app/features/writing/draft_store.dart';
import 'package:literary_life_app/models/work.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app.dart';
import 'support/fake_backend.dart';

void main() {
  group('登入狀態', () {
    testWidgets('沒有登入時顯示登入頁，登入後進入首頁', (tester) async {
      final backend = FakeBackend({
        'POST /auth/login': (_) => {
          'access_token': 'access-1',
          'refresh_token': 'refresh-1',
          'user': testUser.toJson(),
        },
      });
      await pumpApp(tester, backend, session: null);
      expect(find.byType(AuthPage), findsOneWidget);

      await tester.tap(find.text('登入'));
      await tester.pumpAndSettle();
      expect(find.text('請輸入有效的電子郵件'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, '電子郵件'), 'demo@example.com');
      await tester.enterText(find.widgetWithText(TextFormField, '密碼'), 'secret');
      await tester.tap(find.text('登入'));
      await tester.pumpAndSettle();

      expect(find.textContaining('林小滿'), findsOneWidget);
      expect(backend.lastBody('POST', '/auth/login')['issue_refresh_token'], isTrue);
    });

    testWidgets('註冊時要求至少 8 碼密碼，並顯示後端的錯誤', (tester) async {
      final backend = FakeBackend({
        'POST /auth/register': (_) => errorResponse(400, '此 Email 已被註冊'),
      });
      await pumpApp(tester, backend, session: null);
      await tester.tap(find.text('還沒有帳號？註冊'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, '暱稱'), '小滿');
      await tester.enterText(find.widgetWithText(TextFormField, '電子郵件'), 'a@example.com');
      await tester.enterText(find.widgetWithText(TextFormField, '密碼'), '1234567');
      await tester.tap(find.text('註冊'));
      await tester.pumpAndSettle();
      expect(backend.sent('POST', '/auth/register'), isEmpty);

      await tester.enterText(find.widgetWithText(TextFormField, '密碼'), '12345678');
      await tester.tap(find.text('註冊'));
      await tester.pumpAndSettle();
      expect(find.text('此 Email 已被註冊'), findsOneWidget);
    });

    testWidgets('離線開啟時維持登入', (tester) async {
      final offline = FakeBackend({
        for (final path in ['/auth/me', '/inspirations/', '/cycles/', '/quotes/daily'])
          'GET $path': (_) => throw Exception('offline'),
      });
      await pumpApp(tester, offline);
      expect(find.byType(AuthPage), findsNothing);
      expect(find.text('沒有載入成功'), findsOneWidget);
    });

    testWidgets('從 2.x 升級：只有 token 也能直接進入', (tester) async {
      await pumpApp(tester, FakeBackend(), session: const StoredSession(accessToken: 'legacy'));
      expect(find.textContaining('林小滿'), findsOneWidget);
    });

    testWidgets('使用中登入逾時會回到登入頁並說明原因', (tester) async {
      var expired = false;
      final backend = FakeBackend({
        'GET /shares/feed': (_) => expired ? errorResponse(401, '登入已失效') : [feedJson(1)],
        'POST /auth/refresh': (_) => errorResponse(401, '登入已失效'),
      });
      await pumpApp(tester, backend);
      expired = true;
      await openTab(tester, '社群');
      expect(find.byType(AuthPage), findsOneWidget);
      expect(find.text('登入已逾時，請重新登入'), findsOneWidget);
    });
  });

  testWidgets('新增按鈕位於螢幕正中央，導覽列不會蓋住內容', (tester) async {
    await pumpApp(tester, FakeBackend());
    expect(tester.getCenter(tooltip('新增')).dx, 390 / 2);
    final list = tester.getRect(find.byType(ListView).first);
    expect(list.bottom, lessThanOrEqualTo(tester.getTopLeft(find.text('社群')).dy));
  });

  testWidgets('記一筆靈感', (tester) async {
    final backend = FakeBackend({
      'POST /inspirations/': (_) => jsonResponse(inspirationJson(3), 201),
    });
    await pumpApp(tester, backend);
    await tester.tap(tooltip('新增'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('記一筆靈感'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(find.text('寫下發生了什麼，或至少一點細節'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '事件或物品'), '早餐店的收音機');
    // 有未儲存的內容時，關閉前先確認。
    await tester.tap(tooltip('關閉'));
    await tester.pumpAndSettle();
    expect(find.text('捨棄這些內容？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(find.text('靈感已記下'), findsOneWidget);
    final body = backend.lastBody('POST', '/inspirations/');
    expect(body['object_or_event'], '早餐店的收音機');
    expect(body['cycle_id'], 1);
    expect(body['event_time'], endsWith('Z'));
  });

  testWidgets('搜尋靈感不影響首頁的最近靈感', (tester) async {
    final backend = FakeBackend({
      'GET /inspirations/': (request) =>
          request.url.queryParameters.containsKey('keyword') ? <Object>[] : [inspirationJson(1)],
    });
    await pumpApp(tester, backend);
    await openTab(tester, '靈感');
    await tester.enterText(find.byType(TextField), '不存在');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('找不到符合的靈感'), findsOneWidget);
    await openTab(tester, '首頁');
    expect(find.text('騎樓下的雨'), findsOneWidget);
  });

  group('寫作', () {
    Future<void> openNewEditor(WidgetTester tester) async {
      await tester.tap(tooltip('新增'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('開始寫作'));
      await tester.pumpAndSettle();
    }

    testWidgets('寫完發布，再回到首頁', (tester) async {
      final backend = FakeBackend({
        'POST /works/': (_) => jsonResponse(workJson(9, published: false), 201),
        'POST /works/9/publish': (_) => workJson(9),
      });
      final preferences = await pumpApp(tester, backend);
      await openNewEditor(tester);
      await tester.tap(find.text('發布'));
      await tester.pump();
      expect(find.text('先給作品一個標題'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '樓下的貓');
      await tester.enterText(find.byType(TextField).last, '牠在機車坐墊上睡覺。');
      await tester.pumpAndSettle();
      expect(find.textContaining('10 字'), findsOneWidget);
      await tester.tap(find.text('發布'));
      await tester.pumpAndSettle();
      expect(find.text('作品已發布'), findsOneWidget);
      expect(DraftStore(preferences, userId: 1).read(null), isNull);
    });

    testWidgets('關閉編輯器會暫存，下次可以繼續寫', (tester) async {
      await pumpApp(tester, FakeBackend());
      await openNewEditor(tester);
      await tester.enterText(find.byType(TextField).first, '樓下的貓');
      await tester.tap(tooltip('關閉'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已暫存在這台裝置'), findsOneWidget);
      await tester.tap(tooltip('新增'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('繼續寫「樓下的貓」'));
      await tester.pumpAndSettle();
      expect(find.text('已帶回上次還沒儲存的內容'), findsOneWidget);
    });

    testWidgets('AI 潤飾先預覽，套用後可以復原', (tester) async {
      final backend = FakeBackend({
        'POST /ai/help': (_) => {'result': '潤飾後的內文', 'suggestions': <String>[]},
      });
      await pumpApp(tester, backend);
      await openNewEditor(tester);
      await tester.tap(find.text('AI 助手'));
      await tester.pumpAndSettle();
      expect(find.text('先寫一點內文才能使用'), findsNWidgets(2));
      await tester.tap(tooltip('關閉').last);
      await tester.pumpAndSettle();

      final content = find.byType(TextField).last;
      await tester.enterText(content, '原本的內文');
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI 助手'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('潤飾全文'));
      await tester.pumpAndSettle();
      expect(find.text('潤飾後的內文'), findsOneWidget);
      expect(tester.widget<TextField>(content).controller!.text, '原本的內文');

      await tester.tap(find.text('取代目前的內文'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(content).controller!.text, '潤飾後的內文');
      await tester.tap(find.text('復原'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(content).controller!.text, '原本的內文');
    });

    testWidgets('挑選靈感時勾選立即反映在畫面上', (tester) async {
      await pumpApp(tester, FakeBackend());
      await openNewEditor(tester);
      await tester.tap(find.text('靈感'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('騎樓下的雨').last);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);
      await tester.tap(find.text('完成（已選 1）'));
      await tester.pumpAndSettle();
      expect(find.text('靈感 1'), findsOneWidget);
    });
  });

  testWidgets('收藏在動態與文章頁保持一致', (tester) async {
    final backend = FakeBackend({
      'PUT /works/1/bookmark': (_) => {'work_id': 1, 'is_bookmarked': true},
    });
    await pumpApp(tester, backend);
    await openTab(tester, '社群');
    await tester.tap(tooltip('收藏').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('雨停之前'));
    await tester.pumpAndSettle();
    expect(tooltip('取消收藏'), findsOneWidget);
  });

  testWidgets('分享給選取的好友', (tester) async {
    final backend = FakeBackend({
      'POST /shares/': (_) => jsonResponse({'id': 1}, 201),
    });
    await pumpApp(tester, backend);
    await openTab(tester, '社群');
    await tester.tap(find.text('雨停之前'));
    await tester.pumpAndSettle();
    await tester.tap(tooltip('分享給好友或群組'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('周既明').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享（1）'));
    await tester.pumpAndSettle();
    expect(backend.lastBody('POST', '/shares/'), {
      'work_id': 1,
      'target_type': 'friend',
      'target_ids': [2],
    });
    expect(find.text('已分享給 1 位好友'), findsOneWidget);
  });

  testWidgets('維護期間蓋住畫面，結束後自動恢復', (tester) async {
    var maintaining = true;
    final backend = FakeBackend({
      'GET /maintenance/active': (_) =>
          maintaining ? {'is_active': true, 'message': '今晚升級資料庫'} : {'is_active': false},
    });
    await pumpApp(tester, backend);
    expect(find.text('今晚升級資料庫'), findsOneWidget);
    maintaining = false;
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(find.text('今晚升級資料庫'), findsNothing);
  });

  testWidgets('登出後看不到上一位使用者的資料，但保留他的草稿', (tester) async {
    final backend = FakeBackend();
    final preferences = await pumpApp(tester, backend);
    await DraftStore(preferences, userId: 1).write(null, const WorkDraft(title: '草稿'));
    await openTab(tester, '我的');
    await tester.scrollUntilVisible(find.text('登出'), 100);
    await tester.tap(find.text('登出'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登出').last);
    await tester.pumpAndSettle();
    expect(find.byType(AuthPage), findsOneWidget);
    expect(find.textContaining('林小滿'), findsNothing);
    expect(backend.sent('POST', '/auth/logout'), hasLength(1));
    expect(DraftStore(preferences, userId: 1).read(null), isNotNull);
  });

  testWidgets('夜讀模式會記住', (tester) async {
    final preferences = await pumpApp(tester, FakeBackend());
    await openTab(tester, '我的');
    await tester.tap(tooltip('設定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('夜讀'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('夜讀'))).brightness, Brightness.dark);
    expect(preferences.getString('appearance_mode'), 'dark');
  });

  group('語音', () {
    testWidgets('錄音轉成文字後，先讓使用者確認', (tester) async {
      final backend = FakeBackend({
        'POST /ai/transcribe-inspiration': (_) => {'title': '騎樓等雨', 'transcript': '傍晚在騎樓等雨停。'},
      });
      await pumpApp(tester, backend);
      final recorder = FakeRecorder();
      unawaited(showVoiceSheet(tester.element(find.text('首頁')), recorder: recorder));
      await tester.pumpAndSettle();
      await tester.tap(tooltip('開始錄音'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('00:03'), findsOneWidget);
      await tester.tap(tooltip('停止錄音'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('轉成文字'));
      await tester.pumpAndSettle();
      expect(find.text('騎樓等雨'), findsOneWidget);
      expect(find.text('傍晚在騎樓等雨停。'), findsOneWidget);
      expect(backend.sent('POST', '/inspirations/'), isEmpty);
      expect(recorder.disposed, isTrue);
    });

    testWidgets('到達時間上限會自動停止；沒有權限時說明原因', (tester) async {
      await pumpApp(tester, FakeBackend());
      unawaited(
        showVoiceSheet(tester.element(find.text('首頁')), recorder: FakeRecorder(denied: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(tooltip('開始錄音'));
      await tester.pumpAndSettle();
      expect(find.textContaining('沒有麥克風權限'), findsOneWidget);
      await tester.tap(tooltip('關閉'));
      await tester.pumpAndSettle();

      unawaited(showVoiceSheet(tester.element(find.text('首頁')), recorder: FakeRecorder()));
      await tester.pumpAndSettle();
      await tester.tap(tooltip('開始錄音'));
      await tester.pump();
      await tester.pump(VoiceSheet.maxDuration);
      await tester.pumpAndSettle();
      expect(find.text('轉成文字'), findsOneWidget);
    });
  });

  // 溢位在測試中會直接成為錯誤；逐一打開每個畫面，確認在各種尺寸與字級下都排得下。
  group('版面', () {
    const sizes = {
      '小螢幕 360×640': (Size(360, 640), 1.0),
      '小螢幕、字級 1.6 倍': (Size(360, 640), 1.6),
      '手機 390×844': (Size(390, 844), 1.0),
      '平板 768×1024': (Size(768, 1024), 1.0),
      '桌面 1440×900': (Size(1440, 900), 1.0),
    };
    for (final MapEntry(key: name, value: (size, scale)) in sizes.entries) {
      testWidgets(name, (tester) async {
        SharedPreferences.setMockInitialValues({});
        await pumpApp(tester, FakeBackend(), size: size, textScale: scale);

        Future<void> visit(Finder entry, {Finder? close}) async {
          await tester.ensureVisible(entry.first);
          await tester.pumpAndSettle();
          await tester.tap(entry.first);
          await tester.pumpAndSettle();
          await tester.tap((close ?? find.byType(BackButton)).last);
          await tester.pumpAndSettle();
        }

        await visit(find.byTooltip('通知，2 則未讀'));
        await visit(find.text('騎樓下的雨'), close: tooltip('關閉'));
        await visit(tooltip('新增'), close: tooltip('關閉'));

        await openTab(tester, '靈感');
        await visit(find.textContaining('條件'), close: tooltip('關閉'));

        await openTab(tester, '社群');
        await visit(find.text('雨停之前'));
        await visit(tooltip('好友'));
        await tester.tap(tooltip('群組'));
        await tester.pumpAndSettle();
        await visit(find.text('建立群組'), close: tooltip('關閉'));
        await visit(find.text('週二夜讀會'));
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        await openTab(tester, '我的');
        await visit(find.text('我的作品'));
        await visit(find.text('收藏').last);
        await visit(find.text('創作週期'));
        await openTab(tester, '我的'); // 再按一次分頁會捲回頂端
        await tester.tap(tooltip('設定').first);
        await tester.pumpAndSettle();
        for (final sheet in ['編輯個人資料', '修改密碼', '刪除帳號']) {
          await tester.scrollUntilVisible(
            find.text(sheet),
            120,
            scrollable: find
                .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
                .first,
          );
          await visit(find.text(sheet), close: tooltip('關閉'));
        }
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        await tester.tap(tooltip('新增'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('開始寫作'));
        await tester.pumpAndSettle();
        await visit(find.text('AI 助手'), close: tooltip('關閉'));
        await visit(find.text('散文'), close: tooltip('關閉'));
      });
    }

    testWidgets('登入頁', (tester) async {
      await pumpApp(
        tester,
        FakeBackend(),
        session: null,
        size: const Size(360, 640),
        textScale: 1.6,
      );
      await tester.ensureVisible(find.text('還沒有帳號？註冊'));
      await tester.tap(find.text('還沒有帳號？註冊'));
      await tester.pumpAndSettle();
      await pumpApp(tester, FakeBackend(), session: null, size: const Size(1440, 900));
    });
  });
}

class FakeRecorder implements VoiceRecorder {
  FakeRecorder({this.denied = false});

  final bool denied;
  bool disposed = false;

  @override
  Future<void> start() async {
    if (denied) throw const MicrophoneDenied();
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> playOrPause() async {}

  @override
  Stream<bool> get playing => const Stream.empty();

  @override
  Future<({Uint8List bytes, String filename})> read() async =>
      (bytes: Uint8List.fromList([1, 2, 3]), filename: 'voice.m4a');

  @override
  Future<void> discard() async {}

  @override
  Future<void> dispose() async => disposed = true;
}
