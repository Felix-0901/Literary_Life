import 'package:material_ui/material_ui.dart';

/// 間距以 4 為單位。畫面左右留白一律使用 [gutter]。
abstract final class Space {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x10 = 40;
  static const double x12 = 48;

  /// 畫面左右留白；寬螢幕多留一些。
  static double gutter(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= Breakpoints.medium ? x8 : x5;
}

/// 圓角刻意偏小：紙張與印刷品的邊角，不是圓潤的卡片。
abstract final class Radii {
  static const control = BorderRadius.all(Radius.circular(6));
  static const panel = BorderRadius.all(Radius.circular(8));
  static const sheet = Radius.circular(16);
}

abstract final class Breakpoints {
  static const double medium = 600;

  /// 以上改用側邊導覽。
  static const double wide = 840;

  /// 以上首頁分成兩欄。
  static const double spread = 1100;
}

/// 內容寬度上限；一行中文約 34 到 40 字最容易閱讀。
abstract final class Measure {
  static const double reading = 640;
  static const double list = 720;
  static const double form = 400;
}

/// 觸控目標的最小邊長。
const double minTapTarget = 48;

abstract final class Motion {
  static const quick = Duration(milliseconds: 160);
  static const standard = Duration(milliseconds: 240);
  static const curve = Curves.easeOutCubic;
}

/// 全站色彩。文字色與背景的對比皆達 WCAG AA（4.5:1）。
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.surface,
    required this.wash,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.rule,
    required this.gold,
    required this.goldInk,
    required this.seal,
    required this.positive,
    required this.panel,
    required this.onPanel,
    required this.onPanelMuted,
    required this.panelGold,
  });

  /// 日間：米白紙張、墨褐文字。
  static const day = Palette(
    paper: Color(0xFFFAF6F1),
    surface: Color(0xFFFFFDFA),
    wash: Color(0xFFF3ECE2),
    ink: Color(0xFF2C1810),
    inkMuted: Color(0xFF6B5744),
    inkFaint: Color(0xFF7A674F),
    rule: Color(0xFFE4DACD),
    gold: Color(0xFFB8923E),
    goldInk: Color(0xFF80601F),
    seal: Color(0xFFA63A2B),
    positive: Color(0xFF3F6B4A),
    panel: Color(0xFF2C1810),
    onPanel: Color(0xFFF6EEDF),
    onPanelMuted: Color(0xFFCDBBA3),
    panelGold: Color(0xFFD4B15A),
  );

  /// 夜讀：燈下的深褐，不用純黑，長時間閱讀比較不刺眼。
  static const night = Palette(
    paper: Color(0xFF17120E),
    surface: Color(0xFF201A15),
    wash: Color(0xFF2A231C),
    ink: Color(0xFFEDE3D4),
    inkMuted: Color(0xFFC0B09A),
    inkFaint: Color(0xFF9C8B74),
    rule: Color(0xFF372E26),
    gold: Color(0xFFC9A24B),
    goldInk: Color(0xFFDDBB66),
    seal: Color(0xFFE58A78),
    positive: Color(0xFF8FBF9A),
    panel: Color(0xFF261C14),
    onPanel: Color(0xFFF0E6D6),
    onPanelMuted: Color(0xFFBFAE97),
    panelGold: Color(0xFFD4B15A),
  );

  /// 頁面底色。
  final Color paper;

  /// 浮在頁面上的平面：輸入框、選單、底部面板。
  final Color surface;

  /// 選取或分區用的淡色底。
  final Color wash;

  final Color ink;
  final Color inkMuted;
  final Color inkFaint;

  /// 細分隔線。
  final Color rule;

  /// 裝飾用的金色；對比不足以用在文字上。
  final Color gold;

  /// 文字與可點擊元素用的金色。
  final Color goldInk;

  /// 印泥紅：未讀與刪除。
  final Color seal;
  final Color positive;

  /// 每日一句的深色底。
  final Color panel;
  final Color onPanel;
  final Color onPanelMuted;
  final Color panelGold;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      paper: mix(paper, other.paper),
      surface: mix(surface, other.surface),
      wash: mix(wash, other.wash),
      ink: mix(ink, other.ink),
      inkMuted: mix(inkMuted, other.inkMuted),
      inkFaint: mix(inkFaint, other.inkFaint),
      rule: mix(rule, other.rule),
      gold: mix(gold, other.gold),
      goldInk: mix(goldInk, other.goldInk),
      seal: mix(seal, other.seal),
      positive: mix(positive, other.positive),
      panel: mix(panel, other.panel),
      onPanel: mix(onPanel, other.onPanel),
      onPanelMuted: mix(onPanelMuted, other.onPanelMuted),
      panelGold: mix(panelGold, other.panelGold),
    );
  }
}
