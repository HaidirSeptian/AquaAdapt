import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/supabase_config.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_gate.dart';
import 'features/config/supabase_setup_screen.dart';
import 'providers/aqua_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');

  final sharedPrefs = await SharedPreferences.getInstance();
  await SupabaseConfig.initialize();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPrefs),
      ],
      child: const AquaAdaptApp(),
    ),
  );
}

class AquaAdaptApp extends StatelessWidget {
  const AquaAdaptApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AquaAdapt',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: SupabaseConfig.isConfigured
          ? const AuthGate()
          : const SupabaseSetupScreen(),
    );
  }
}
