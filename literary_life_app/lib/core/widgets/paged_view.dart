import 'package:material_ui/material_ui.dart';

import '../loadable.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'frame.dart';
import 'states.dart';

/// 清單頁的共同行為：載入中、空白、錯誤、下拉更新、往下自動載入。
class PagedView<T> extends StatefulWidget {
  const PagedView({
    required this.controller,
    required this.itemBuilder,
    required this.empty,
    this.header,
    this.maxWidth = Measure.list,
    this.gutter,
    this.separated = true,
    super.key,
  });

  final PagedController<T> controller;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final Widget empty;

  /// 與清單一起捲動的刊頭；載入失敗或沒有內容時仍會顯示。
  final Widget? header;
  final double maxWidth;

  /// 放在已有留白的面板裡時設為 0。
  final double? gutter;
  final bool separated;

  @override
  State<PagedView<T>> createState() => _PagedViewState<T>();
}

class _PagedViewState<T> extends State<PagedView<T>> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.ensureLoaded();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => RefreshIndicator(
      onRefresh: widget.controller.refresh,
      color: context.colors.goldInk,
      backgroundColor: context.colors.surface,
      child: ContentFrame(
        maxWidth: widget.maxWidth,
        gutter: widget.gutter,
        builder: (context, padding) => CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (widget.header != null)
              SliverPadding(
                padding: padding,
                sliver: SliverToBoxAdapter(child: widget.header),
              ),
            _content(padding),
          ],
        ),
      ),
    ),
  );

  Widget _content(EdgeInsets padding) {
    final controller = widget.controller;
    final items = controller.items;
    if (items.isEmpty) {
      final error = controller.error;
      if (error != null) {
        return SliverFillRemaining(
          hasScrollBody: false,
          child: Notice.error(message: error, onRetry: controller.refresh),
        );
      }
      if (controller.isInitialLoading) {
        return SliverPadding(
          padding: padding,
          sliver: const SliverToBoxAdapter(child: ListPlaceholder()),
        );
      }
      return SliverFillRemaining(hasScrollBody: false, child: widget.empty);
    }
    return SliverPadding(
      padding: padding.copyWith(bottom: Space.x8),
      sliver: SliverList.separated(
        itemCount: items.length + 1,
        separatorBuilder: (_, index) =>
            widget.separated && index < items.length - 1 ? const Divider() : const SizedBox(),
        itemBuilder: (context, index) => index < items.length
            ? widget.itemBuilder(context, items[index], index)
            : _Footer(controller: controller),
      ),
    );
  }
}

/// 捲到清單底部才會被建立，出現時就去載入下一頁。
class _Footer extends StatelessWidget {
  const _Footer({required this.controller});

  final PagedController<Object?> controller;

  @override
  Widget build(BuildContext context) {
    if (controller.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.x4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(controller.error!, style: context.type.caption)),
            QuietLink('再試一次', onPressed: controller.loadMore),
          ],
        ),
      );
    }
    if (!controller.hasMore) return const SizedBox(height: Space.x4);
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.loadMore());
    return const LoadingIndicatorBox();
  }
}
