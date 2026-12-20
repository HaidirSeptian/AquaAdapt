import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_profile.dart';

/// Repository autentikasi pembudidaya dan manajemen profil multi-tenant.
class AuthRepository {
  final SupabaseClient _client;

  const AuthRepository(this._client);

  /// Stream perubahan sesi autentikasi Supabase secara real-time.
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  /// Pengguna yang sedang terautentikasi saat ini.
  User? get currentUser => _client.auth.currentUser;

  /// Sesi aktif saat ini.
  Session? get currentSession => _client.auth.currentSession;

  /// Masuk menggunakan email dan kata sandi.
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Mendaftarkan akun pembudidaya baru beserta metadata `full_name` & `farm_name`
  /// yang langsung disinkronkan oleh trigger database `handle_new_user`.
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String farmName,
  }) async {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: <String, dynamic>{
        'full_name': fullName.trim(),
        'farm_name': farmName.trim(),
      },
    );
  }

  /// Mengakhiri sesi pengguna saat ini.
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  /// Mengirim tautan pengaturan ulang kata sandi ke email pengguna.
  Future<void> resetPassword({
    required String email,
    String? redirectTo,
  }) async {
    await _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: redirectTo,
    );
  }

  /// Mengambil data profil pembudidaya dari tabel `public.profiles`.
  Future<UserProfile?> getProfile({String? userId}) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) {
      return null;
    }

    final data = await _client
        .from('profiles')
        .select()
        .eq('id', uid)
        .maybeSingle();

    if (data == null) {
      return null;
    }
    return UserProfile.fromJson(data);
  }

  /// Mendengarkan perubahan profil pembudidaya secara real-time.
  Stream<UserProfile?> watchProfile(String userId) {
    if (userId.trim().isEmpty) {
      return Stream<UserProfile?>.value(null);
    }

    return _client
        .from('profiles')
        .stream(primaryKey: const <String>['id'])
        .eq('id', userId.trim())
        .map((rows) {
          if (rows.isEmpty) return null;
          return UserProfile.fromJson(rows.first);
        });
  }

  /// Memperbarui data profil pembudidaya yang sedang masuk.
  Future<UserProfile> updateProfile({
    required String fullName,
    required String farmName,
    String? phone,
    String? location,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) {
      throw StateError('Sesi pengguna tidak ditemukan. Silakan masuk kembali.');
    }

    final payload = <String, dynamic>{
      'id': uid,
      'full_name': fullName.trim(),
      'farm_name': farmName.trim(),
      if (phone != null) 'phone': phone.trim(),
      if (location != null) 'location': location.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    final updated = await _client
        .from('profiles')
        .upsert(payload)
        .select()
        .single();

    return UserProfile.fromJson(updated);
  }
}
