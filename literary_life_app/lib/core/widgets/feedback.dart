import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

extension Notifications on BuildContext {
  /// 畫面底部的簡短通知。寬螢幕上限制寬度並置中；[clearance] 是要避開的底部工具列高度。
  void notify(String message, {String? actionLabel, VoidCallback? onAction, double clearance = 0}) {
    final side = math.max(Space.x5, (MediaQuery.sizeOf(this).width - 440) / 2);
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          margin: EdgeInsets.fromLTRB(side, 0, side, Space.x4 + clearance),
          action: actionLabel == null
              ? null
              : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
          persist: false,
        ),
      );
  }

  void notifyError(Object error) => notify(ApiException.describe(error));
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Text(message),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: context.colors.inkMuted),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: destructive ? TextButton.styleFrom(foregroundColor: context.colors.seal) : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 送出期間停用並顯示進度的主要按鈕；寬度不變，畫面不會跳動。
class SubmitButton extends StatelessWidget {
  const SubmitButton({required this.label, required this.onPressed, this.busy = false, super.key});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: busy ? 0 : 1, child: Text(label)),
          if (busy)
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: context.colors.inkMuted,
                semanticsLabel: '處理中',
              ),
            ),
        ],
      ),
    ),
  );
}

/// 表單上方的錯誤訊息。
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: Motion.quick,
    curve: Motion.curve,
    alignment: Alignment.topCenter,
    child: message == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(bottom: Space.x4),
            child: Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.error_outline, size: 18, color: context.colors.seal),
                  ),
                  const SizedBox(width: Space.x2),
                  Expanded(
                    child: Text(
                      message!,
                      style: context.type.caption.copyWith(color: context.colors.seal),
                    ),
                  ),
                ],
              ),
            ),
          ),
  );
}
