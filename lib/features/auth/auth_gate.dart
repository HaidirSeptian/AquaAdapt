import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/aqua_providers.dart';
import '../shell/main_shell.dart';
import 'login_screen.dart';

/// Auth Gate: mendengarkan `authStateProvider` Supabase.
/// Jika belum login -> tampilkan [LoginScreen].
/// Jika sudah login -> masuk ke [MainShell].
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(authStateProvider);

    return authAsync.when(
      data: (authState) {
        final session = authState.session;
        if (session != null) {
          return const MainShell();
        }
        return const LoginScreen();
      },
      loading: () => Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/images/aquaadapt_logo_full.png',
                height: 156,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              ),
              const SizedBox(height: 24),
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
      error: (_, _) => const LoginScreen(),
    );
  }
}
