import 'package:material_ui/material_ui.dart';

import 'fonts.dart';
import 'tokens.dart';

/// 字級與用途。標題與閱讀用襯線體，操作與說明用系統黑體。
///
/// 只使用 400 與 600 兩種粗細：中文字型每多一種粗細就要多附約 2.5 MB。
class AppType {
  const AppType(this._colors);

  final Palette _colors;

  TextStyle _serif(double size, double height, [FontWeight weight = FontWeight.w600]) => TextStyle(
    fontFamily: serifFamily,
    fontSize: size,
    height: height,
    fontWeight: weight,
    color: _colors.ink,
    leadingDistribution: TextLeadingDistribution.even,
  );

  TextStyle _sans(double size, double height, Color color, [FontWeight weight = FontWeight.w400]) =>
      TextStyle(
        fontFamily: sansFamily,
        fontSize: size,
        height: height,
        fontWeight: weight,
        color: color,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// 刊頭、文章標題。
  TextStyle get display => _serif(28, 1.4);

  /// 頁面標題。
  TextStyle get title => _serif(24, 1.4);

  /// 清單中的作品標題。
  TextStyle get heading => _serif(20, 1.45);

  /// 區塊標題、子頁面標題。
  TextStyle get section => _serif(17, 1.5);

  /// 文章內文與編輯器。行高 2 倍，接近文學書籍的行距。
  TextStyle get reading => _serif(17, 2, FontWeight.w400);

  /// 襯線體的短文摘。
  TextStyle get excerpt => _serif(15, 1.8, FontWeight.w400).copyWith(color: _colors.inkMuted);

  TextStyle get body => _sans(15, 1.65, _colors.ink);
  TextStyle get bodyMuted => _sans(15, 1.65, _colors.inkMuted);
  TextStyle get label => _sans(15, 1.4, _colors.ink, FontWeight.w600);
  TextStyle get caption => _sans(13, 1.5, _colors.inkFaint);
  TextStyle get captionStrong => _sans(13, 1.5, _colors.inkMuted, FontWeight.w600);

  /// 文體、分類等標題上方的小字。
  TextStyle get kicker =>
      _sans(12, 1.4, _colors.goldInk, FontWeight.w600).copyWith(letterSpacing: 1);
}

extension ThemeAccess on BuildContext {
  Palette get colors => Theme.of(this).extension<Palette>()!;
  AppType get type => AppType(colors);
}
