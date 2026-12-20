import 'package:supabase_flutter/supabase_flutter.dart';

/// Konfigurasi produksi Supabase untuk AquaAdapt.
///
/// Wajib disuplai saat kompilasi/eksekusi menggunakan:
/// `--dart-define=SUPABASE_URL=https://xxxx.supabase.co`
/// `--dart-define=SUPABASE_ANON_KEY=eyJ...`
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// Nama bucket Supabase Storage untuk snapshot kamera kolam asli.
  static const String pondSnapshotsBucket = 'pond-snapshots';

  /// Kunci penyimpanan lokal khusus untuk ID perangkat terakhir yang dipilih.
  static const String selectedDevicePrefsKey = 'selected_device_id';

  static bool _isInitialized = false;

  /// Menandakan apakah `Supabase.initialize` sudah berhasil dipanggil.
  static bool get isInitialized => _isInitialized;

  /// Memvalidasi apakah `SUPABASE_URL` dan `SUPABASE_ANON_KEY` telah diisi dengan format valid.
  static bool get isConfigured {
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();
    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null) return false;
    final validScheme = uri.scheme == 'https' || uri.scheme == 'http';
    return validScheme && uri.host.isNotEmpty;
  }

  /// Daftar variabel konfigurasi yang belum disuplai atau tidak valid untuk diagnostik UI.
  static List<String> get configurationIssues {
    final issues = <String>[];
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();

    if (trimmedUrl.isEmpty) {
      issues.add('SUPABASE_URL belum diisi.');
    } else {
      final uri = Uri.tryParse(trimmedUrl);
      final valid = uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty;
      if (!valid) {
        issues.add('Format SUPABASE_URL tidak valid (gunakan URL https://...).');
      }
    }

    if (trimmedKey.isEmpty) {
      issues.add('SUPABASE_ANON_KEY belum diisi.');
    }

    return issues;
  }

  /// Menginisialisasi SDK Supabase hanya apabila kredensial `--dart-define` tersedia.
  static Future<void> initialize() async {
    if (_isInitialized || !isConfigured) {
      return;
    }
    await Supabase.initialize(
      url: url.trim(),
      publishableKey: anonKey.trim(),
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
    _isInitialized = true;
  }

  /// Mengambil instance `SupabaseClient` aktif.
  /// Melempar `StateError` jika dipanggil sebelum konfigurasi diinisialisasi.
  static SupabaseClient get client {
    if (!_isInitialized) {
      throw StateError(
        'Supabase belum diinisialisasi. Pastikan SUPABASE_URL dan SUPABASE_ANON_KEY '
        'disuplai melalui --dart-define.',
      );
    }
    return Supabase.instance.client;
  }

  /// Mengambil instance `SupabaseClient` atau `null` bila belum terkonfigurasi.
  static SupabaseClient? get clientOrNull =>
      _isInitialized ? Supabase.instance.client : null;
}
