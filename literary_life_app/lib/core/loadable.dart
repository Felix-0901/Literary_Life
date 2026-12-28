import 'package:flutter/foundation.dart';

import 'api/api_exception.dart';

/// 會在關閉後忽略通知的 ChangeNotifier；非同步工作完成時，畫面可能已經離開。
abstract class SafeNotifier extends ChangeNotifier {
  bool _disposed = false;

  bool get isDisposed => _disposed;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 清單的共用狀態：第一次載入、重新整理、往下載入更多與錯誤。
///
/// 每次重新載入都會換一個版本號，較慢回來的舊請求會被丟棄，
/// 連續輸入搜尋文字時不會出現「後打的字顯示先前的結果」。
abstract class PagedController<T> extends SafeNotifier {
  PagedController({this.pageSize = 20});

  final int pageSize;

  List<T> _items = const [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _loaded = false;
  bool _hasMore = true;
  String? _error;
  int _version = 0;

  List<T> get items => _items;
  bool get isLoading => _loading;
  bool get isLoadingMore => _loadingMore;
  bool get hasLoaded => _loaded;
  bool get hasMore => _hasMore;

  /// 最近一次載入失敗的原因。已有內容時仍會保留舊內容。
  String? get error => _error;

  /// 尚無內容、第一次載入中，畫面應顯示載入狀態而不是「沒有資料」。
  bool get isInitialLoading => _items.isEmpty && !_loaded && _error == null;

  @protected
  Future<List<T>> fetchPage(int skip, int limit);

  Future<void> ensureLoaded() async {
    if (!_loaded && !_loading) await refresh();
  }

  Future<void> refresh() async {
    final version = ++_version;
    _loading = true;
    _loadingMore = false;
    _error = null;
    notifyListeners();
    try {
      final page = await fetchPage(0, pageSize);
      if (version != _version) return;
      _items = page;
      _hasMore = page.length >= pageSize;
      _loaded = true;
    } catch (error) {
      if (version != _version) return;
      _error = ApiException.describe(error);
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (_loading || _loadingMore || !_hasMore || !_loaded) return;
    final version = _version;
    _loadingMore = true;
    _error = null;
    notifyListeners();
    try {
      final page = await fetchPage(_items.length, pageSize);
      if (version != _version) return;
      _items = [..._items, ...page];
      _hasMore = page.length >= pageSize;
    } catch (error) {
      if (version != _version) return;
      _error = ApiException.describe(error);
    }
    _loadingMore = false;
    notifyListeners();
  }

  /// 清空內容並重新載入（切換分類、改變搜尋條件）。
  @protected
  Future<void> reset() {
    _items = const [];
    _loaded = false;
    _hasMore = true;
    return refresh();
  }

  @protected
  void updateItems(List<T> Function(List<T> items) change) {
    _items = List.unmodifiable(change(_items));
    notifyListeners();
  }
}
