import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/api/api_client.dart';
import 'core/api/token_store.dart';
import 'core/theme/fonts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Noto Serif TC',
      'Noto Sans TC',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final (preferences, _) = await (SharedPreferences.getInstance(), loadAppFonts()).wait;
  runApp(
    LiteraryLifeApp(
      api: ApiClient(tokens: const SecureTokenStore()),
      preferences: preferences,
    ),
  );
}
