import 'package:material_ui/material_ui.dart';

import '../core/theme/tokens.dart';
import '../core/theme/typography.dart';
import '../core/widgets/frame.dart';

/// 讀取登入狀態期間的畫面。不刻意停留；2.x 固定等 3 秒才進入。
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Seal('拾', size: 72, filled: true),
          const SizedBox(height: Space.x5),
          Text('拾字日常', style: context.type.display),
        ],
      ),
    ),
  );
}
