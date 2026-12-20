import 'package:material_ui/material_ui.dart';

import '../../core/config/supabase_config.dart';
import '../../core/theme/app_theme.dart';

/// Layar diagnostik konfigurasi produksi apabila parameter `--dart-define`
/// `SUPABASE_URL` atau `SUPABASE_ANON_KEY` belum disuplai saat menjalankan aplikasi.
class SupabaseSetupScreen extends StatelessWidget {
  const SupabaseSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final issues = SupabaseConfig.configurationIssues;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Row(
          children: <Widget>[
            Icon(Icons.warning_amber_rounded, color: AppTheme.warning, size: 22),
            SizedBox(width: 10),
            Text('Konfigurasi Backend AquaAdapt'),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppTheme.warning.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'KONFIGURASI PRODUKSI DIPERLUKAN',
                          style: AppTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.warning,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Kredensial Supabase Belum Ditemukan',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'AquaAdapt berjalan dalam mode produksi penuh tanpa data simulasi. '
                        'Harap sertakan parameter koneksi Supabase melalui argumen --dart-define.',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      if (issues.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.danger.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppTheme.danger.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: issues
                                .map(
                                  (issue) => Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        const Padding(
                                          padding: EdgeInsets.only(top: 3),
                                          child: Icon(
                                            Icons.error_outline_rounded,
                                            size: 16,
                                            color: AppTheme.danger,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            issue,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: AppTheme.danger,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const Text(
                        'Contoh perintah menjalankan aplikasi:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: SelectableText(
                          'flutter run \\\n'
                          '  --dart-define=SUPABASE_URL=https://PROJECT_ID.supabase.co \\\n'
                          '  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY',
                          style: AppTheme.mono(
                            fontSize: 12,
                            color: const Color(0xFFE2E8F0),
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
