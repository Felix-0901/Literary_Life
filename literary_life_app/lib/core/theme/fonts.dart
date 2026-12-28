import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// 襯線體：標題與內文閱讀。隨 App 附上常用字子集（Noto Serif TC）。
const serifFamily = 'LiterarySerif';

/// 介面文字。手機與桌面使用系統的繁體中文字型；瀏覽器沒有系統字型可用，
/// 因此網頁版附上只含介面用字的 Noto Sans TC 子集。
const String? sansFamily = kIsWeb ? 'LiterarySans' : null;

const _nativeAssets = ['assets/fonts/serif-400.ttf', 'assets/fonts/serif-600.ttf'];

const _webFonts = {
  serifFamily: ['fonts/serif-400.woff2', 'fonts/serif-600.woff2'],
  'LiterarySans': ['fonts/sans-400.woff2', 'fonts/sans-600.woff2'],
};

/// 在畫面出現之前載入字型，避免先顯示預設字型再跳一下。
///
/// 任何一個檔案失敗都不影響使用：缺字與載入失敗時，引擎會改用系統或
/// Noto Sans TC 的備用字型。
Future<void> loadAppFonts() async {
  if (kIsWeb) {
    await Future.wait([
      for (final MapEntry(key: family, value: paths) in _webFonts.entries)
        _load(family, paths.map(_fetch)),
    ]).timeout(const Duration(seconds: 8), onTimeout: () => const []);
  } else {
    await _load(serifFamily, _nativeAssets.map(rootBundle.load));
  }
}

Future<void> _load(String family, Iterable<Future<ByteData>> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(file);
  }
  try {
    await loader.load();
  } catch (error) {
    debugPrint('字型 $family 載入失敗，改用備用字型：$error');
  }
}

Future<ByteData> _fetch(String path) async {
  final response = await http.get(Uri.base.resolve(path));
  if (response.statusCode != 200) throw StateError('$path：${response.statusCode}');
  return ByteData.sublistView(response.bodyBytes);
}
