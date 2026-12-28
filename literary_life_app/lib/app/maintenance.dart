import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api/api_exception.dart';
import '../core/loadable.dart';
import '../core/widgets/states.dart';
import '../data/record_repositories.dart';

/// 是否正在維護。平常每五分鐘確認一次；維護中改為每 20 秒，結束後畫面會自動恢復。
class MaintenanceController extends SafeNotifier {
  MaintenanceController(this._repository) {
    _schedule();
  }

  final SystemRepository _repository;
  Timer? _timer;
  String? _message;

  String? get message => _message;

  /// 任何 API 回報維護中時呼叫。
  void enter(String message) {
    if (_message == message) return;
    _message = message;
    notifyListeners();
    _schedule();
  }

  Future<void> check() async {
    try {
      final message = await _repository.maintenanceMessage();
      if (message != _message) {
        _message = message;
        notifyListeners();
      }
    } on ApiException {
      // 連不上不代表維護結束，保持目前狀態。
    }
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (isDisposed) return;
    _timer = Timer(
      _message == null ? const Duration(minutes: 5) : const Duration(seconds: 20),
      check,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// 維護期間蓋住整個 App，底下的頁面與輸入內容都保留。
class MaintenanceGate extends StatefulWidget {
  const MaintenanceGate({required this.controller, required this.child, super.key});

  final MaintenanceController controller;
  final Widget child;

  @override
  State<MaintenanceGate> createState() => _MaintenanceGateState();
}

class _MaintenanceGateState extends State<MaintenanceGate> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: widget.controller.check);
    widget.controller.check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    child: widget.child,
    builder: (context, child) {
      final message = widget.controller.message;
      return Stack(
        children: [
          ExcludeFocus(
            excluding: message != null,
            child: ExcludeSemantics(excluding: message != null, child: child),
          ),
          if (message != null)
            Positioned.fill(
              child: Material(
                child: SafeArea(
                  child: Notice(
                    title: '維護中',
                    message: message,
                    actionLabel: '重新整理',
                    onAction: widget.controller.check,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
