import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// 手機從底部滑出；寬螢幕改為置中的對話框，不會橫跨整個視窗。
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  if (MediaQuery.sizeOf(context).width >= Breakpoints.medium) {
    return showDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      builder: (context) => Dialog(
        backgroundColor: context.colors.paper,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(Space.x8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
          child: builder(context),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: builder(context),
    ),
  );
}

/// 面板的共同骨架：標題列、可捲動內容、固定在底部的操作。
///
/// 內容會避開螢幕鍵盤；2.x 的「記一筆靈感」沒有處理，輸入時欄位會被鍵盤蓋住。
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    required this.title,
    required this.child,
    this.footer,
    this.onBack,
    this.scrollable = true,
    this.closable = true,
    super.key,
  });

  final String title;
  final Widget child;
  final Widget? footer;
  final VoidCallback? onBack;

  /// [child] 自己會捲動（例如長清單）時設為 false。
  final bool scrollable;
  final bool closable;

  static const _side = Space.x5;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final padded = Padding(
      padding: EdgeInsets.fromLTRB(_side, 0, _side, footer == null ? Space.x6 : Space.x4),
      child: child,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(_side, Space.x2, Space.x2, Space.x1),
              child: Row(
                children: [
                  if (onBack != null)
                    Transform.translate(
                      offset: const Offset(-13, 0),
                      child: IconButton(
                        onPressed: onBack,
                        tooltip: '返回',
                        icon: const Icon(Icons.arrow_back),
                      ),
                    ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: context.type.section,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (closable)
                    IconButton(
                      onPressed: () => Navigator.maybePop(context),
                      tooltip: '關閉',
                      icon: const Icon(Icons.close),
                    )
                  else
                    const SizedBox(height: minTapTarget),
                ],
              ),
            ),
            Flexible(child: scrollable ? SingleChildScrollView(child: padded) : padded),
            if (footer != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: context.colors.rule)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(_side, Space.x3, _side, Space.x3),
                  child: footer,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 可以勾選的一列；勾選框的右緣與內容邊線對齊。
class CheckRow extends StatelessWidget {
  const CheckRow({
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.leading,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final String? subtitle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.x2),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: Space.x4)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: context.type.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.x4),
                SizedBox.square(
                  dimension: 20,
                  child: Checkbox(
                    value: value,
                    onChanged: onChanged == null ? null : (checked) => onChanged(checked!),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 面板或設定頁裡的一列選項。
class OptionRow extends StatelessWidget {
  const OptionRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.destructive = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? context.colors.seal : context.colors.ink;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.x3),
          child: Row(
            children: [
              Icon(icon, size: 22, color: destructive ? color : context.colors.inkMuted),
              const SizedBox(width: Space.x4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.type.body.copyWith(color: color)),
                    if (subtitle != null) Text(subtitle!, style: context.type.caption),
                  ],
                ),
              ),
              const SizedBox(width: Space.x2),
              trailing ??
                  Transform.translate(
                    // 箭頭字符右側有留白，推回後才與分隔線右端對齊。
                    offset: const Offset(6, 0),
                    child: Icon(Icons.chevron_right, size: 20, color: context.colors.inkFaint),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
