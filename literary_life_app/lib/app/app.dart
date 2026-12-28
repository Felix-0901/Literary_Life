import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api/api_client.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/appearance_controller.dart';
import '../data/ai_repository.dart';
import '../data/auth_repository.dart';
import '../data/record_repositories.dart';
import '../data/social_repository.dart';
import '../data/work_repository.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_page.dart';
import '../features/community/bookmark_controller.dart';
import '../features/community/feed_controller.dart';
import '../features/cycles/cycle_controller.dart';
import '../features/home/quote_controller.dart';
import '../features/inspirations/inspiration_controller.dart';
import '../features/notifications/notification_controller.dart';
import '../features/profile/my_works_controller.dart';
import '../features/writing/draft_store.dart';
import 'maintenance.dart';
import 'shell.dart';
import 'splash.dart';

class LiteraryLifeApp extends StatefulWidget {
  const LiteraryLifeApp({required this.api, required this.preferences, super.key});

  final ApiClient api;
  final SharedPreferences preferences;

  @override
  State<LiteraryLifeApp> createState() => _LiteraryLifeAppState();
}

class _LiteraryLifeAppState extends State<LiteraryLifeApp> {
  late final _appearance = AppearanceController(widget.preferences);
  late final _auth = AuthController(api: widget.api, repository: AuthRepository(widget.api));
  late final _maintenance = MaintenanceController(SystemRepository(widget.api));

  @override
  void initState() {
    super.initState();
    widget.api.onMaintenance = _maintenance.enter;
    _auth.restore();
  }

  @override
  void dispose() {
    _maintenance.dispose();
    _auth.dispose();
    _appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.api;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _appearance),
        ChangeNotifierProvider.value(value: _auth),
        Provider.value(value: AuthRepository(api)),
        Provider.value(value: InspirationRepository(api)),
        Provider.value(value: CycleRepository(api)),
        Provider.value(value: QuoteRepository(api)),
        Provider.value(value: NotificationRepository(api)),
        Provider.value(value: SystemRepository(api)),
        Provider.value(value: WorkRepository(api)),
        Provider.value(value: FriendRepository(api)),
        Provider.value(value: GroupRepository(api)),
        Provider.value(value: AiRepository(api)),
      ],
      child: Consumer2<AuthController, AppearanceController>(
        builder: (context, auth, appearance, _) {
          final userId = auth.status == SessionStatus.signedIn ? auth.user?.id : null;
          return _UserScope(
            // 換人登入時整棵樹重建：上一位使用者的資料與開到一半的頁面都不會留下。
            key: ValueKey(userId),
            userId: userId,
            preferences: widget.preferences,
            child: MaterialApp(
              title: '拾字日常',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.day,
              darkTheme: AppTheme.night,
              themeMode: appearance.mode,
              // 固定臺灣繁體：系統選單才會是中文，漢字也才會使用正確的字形。
              locale: const Locale.fromSubtags(
                languageCode: 'zh',
                scriptCode: 'Hant',
                countryCode: 'TW',
              ),
              supportedLocales: const [
                Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'),
              ],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) =>
                  MaintenanceGate(controller: _maintenance, child: child ?? const SizedBox()),
              home: switch (auth.status) {
                SessionStatus.restoring => const SplashPage(),
                SessionStatus.signedOut => const AuthPage(),
                SessionStatus.signedIn => const AppShell(),
              },
            ),
          );
        },
      ),
    );
  }
}

/// 只屬於目前使用者的狀態。
class _UserScope extends StatelessWidget {
  const _UserScope({
    required this.userId,
    required this.preferences,
    required this.child,
    super.key,
  });

  final int? userId;
  final SharedPreferences preferences;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final userId = this.userId;
    if (userId == null) return child;
    return MultiProvider(
      providers: [
        Provider(create: (_) => DraftStore(preferences, userId: userId)),
        ChangeNotifierProvider(create: (context) => QuoteController(context.read())),
        ChangeNotifierProvider(create: (context) => InspirationController(context.read())),
        ChangeNotifierProvider(create: (context) => CycleController(context.read())),
        ChangeNotifierProvider(create: (context) => MyWorksController(context.read())),
        ChangeNotifierProvider(create: (context) => FeedController(context.read())),
        ChangeNotifierProvider(create: (context) => BookmarkController(context.read())),
        ChangeNotifierProvider(create: (context) => NotificationController(context.read())),
      ],
      child: child,
    );
  }
}
