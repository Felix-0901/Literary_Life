import 'package:flutter_test/flutter_test.dart';
import 'package:literary_life_app/app/app.dart';
import 'package:literary_life_app/core/api/token_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// 以假後端啟動完整的 App。
Future<SharedPreferences> pumpApp(
  WidgetTester tester,
  FakeBackend backend, {
  StoredSession? session = signedIn,
  Size size = const Size(390, 844),
  double textScale = 1,
  Map<String, Object> preferences = const {},
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  SharedPreferences.setMockInitialValues(preferences);
  final stored = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    LiteraryLifeApp(
      api: backend.client(session: session),
      preferences: stored,
    ),
  );
  await tester.pumpAndSettle();
  // 每個測試結束前拆掉 App，定時更新的計時器才會停止。
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  return stored;
}

Finder tooltip(String message) => find.byTooltip(message);

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}
