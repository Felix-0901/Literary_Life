import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 外觀偏好：日夜模式與閱讀字級，存在本機。
class AppearanceController extends ChangeNotifier {
  AppearanceController(this._preferences)
    : _mode = ThemeMode.values.asNameMap()[_preferences.getString(_modeKey)] ?? ThemeMode.system,
      _textScale = _preferences.getDouble(_scaleKey) ?? 1;

  static const _modeKey = 'appearance_mode';
  static const _scaleKey = 'reading_scale';

  /// 只影響文章與編輯器的內文；介面文字跟隨系統的字級設定。
  static const readingScales = [(0.9, '小'), (1.0, '標準'), (1.15, '大'), (1.3, '特大')];

  final SharedPreferences _preferences;
  ThemeMode _mode;
  double _textScale;

  ThemeMode get mode => _mode;
  double get readingScale => _textScale;

  Future<void> setMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    await _preferences.setString(_modeKey, mode.name);
  }

  Future<void> setReadingScale(double scale) async {
    if (scale == _textScale) return;
    _textScale = scale;
    notifyListeners();
    await _preferences.setDouble(_scaleKey, scale);
  }
}
