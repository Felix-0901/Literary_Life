import 'dart:async';

import '../../core/api/api_exception.dart';
import '../../core/loadable.dart';
import '../../data/record_repositories.dart';
import '../../models/records.dart';

class NotificationController extends PagedController<AppNotification> {
  NotificationController(this._repository);

  /// 2.x 每 5 秒下載整份通知；現在每分鐘只查一次未讀數量，且只在前景執行。
  static const pollInterval = Duration(minutes: 1);

  final NotificationRepository _repository;
  Timer? _timer;
  int _unread = 0;

  int get unread => _unread;

  @override
  Future<List<AppNotification>> fetchPage(int skip, int limit) =>
      _repository.list(skip: skip, limit: limit);

  void startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) => refreshUnread());
    refreshUnread();
  }

  void stopPolling() => _timer?.cancel();

  Future<void> refreshUnread() async {
    try {
      final count = await _repository.unreadCount();
      if (count == _unread) return;
      _unread = count;
      notifyListeners();
    } on ApiException {
      // 背景更新失敗不打擾使用者，下一次再試。
    }
  }

  Future<void> markRead(AppNotification notification) async {
    if (notification.isRead) return;
    updateItems(
      (items) => [for (final item in items) item.id == notification.id ? item.asRead() : item],
    );
    try {
      await _repository.markRead(notification.id);
    } on ApiException {
      // 沒有標記成功時，下次載入仍會顯示未讀，不影響開啟內容。
    }
    await refreshUnread();
  }

  Future<void> markAllRead() async {
    await _repository.markAllRead();
    updateItems((items) => [for (final item in items) item.asRead()]);
    _unread = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}
