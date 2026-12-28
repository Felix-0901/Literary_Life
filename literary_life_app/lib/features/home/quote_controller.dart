import '../../core/api/api_exception.dart';
import '../../core/loadable.dart';
import '../../data/record_repositories.dart';
import '../../models/records.dart';

class QuoteController extends SafeNotifier {
  QuoteController(this._repository);

  /// 連不上後端時仍有內容可看。
  static const fallback = Quote(id: 0, content: '把生活拾起，寫成文字。', author: '拾字日常');

  final QuoteRepository _repository;
  Quote _quote = fallback;
  DateTime? _loadedAt;
  bool _busy = false;

  Quote get quote => _quote;
  bool get isBusy => _busy;

  /// 收藏與換句需要真正的句子編號。
  bool get isAvailable => _quote.id != 0;

  /// 一天只需要載入一次；App 隔夜未關閉時，回到前景會換成新的一句。
  Future<void> loadDaily({DateTime? now}) async {
    final today = now ?? DateTime.now();
    final loaded = _loadedAt;
    if (_busy) return;
    if (loaded != null && loaded.day == today.day && today.difference(loaded).inDays == 0) return;
    await _replace(_repository.daily, onSuccess: () => _loadedAt = today);
  }

  Future<void> showAnother() async {
    if (_busy) return;
    await _replace(() => _repository.another(exclude: _quote.id));
  }

  Future<void> _replace(Future<Quote> Function() load, {void Function()? onSuccess}) async {
    _busy = true;
    notifyListeners();
    try {
      _quote = await load();
      onSuccess?.call();
    } on ApiException {
      // 每日一句不是必要內容，失敗時保留目前的句子即可。
    }
    _busy = false;
    notifyListeners();
  }

  /// 先更新畫面再送出，失敗時還原並拋出錯誤。
  Future<void> toggleFavorite() async {
    final target = _quote;
    final value = !target.isFavorite;
    _quote = target.withFavorite(value);
    notifyListeners();
    try {
      await _repository.setFavorite(target.id, value: value);
    } catch (_) {
      if (_quote.id == target.id) _quote = target;
      notifyListeners();
      rethrow;
    }
  }
}
