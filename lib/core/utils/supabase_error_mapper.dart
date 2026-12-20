import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Mengubah exception teknis Supabase / jaringan menjadi pesan Bahasa Indonesia yang jelas.
class SupabaseErrorMapper {
  const SupabaseErrorMapper._();

  static String toUserMessage(Object error) {
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return 'Email atau kata sandi yang Anda masukkan salah.';
      }
      if (msg.contains('user already registered') ||
          msg.contains('already been registered')) {
        return 'Email ini sudah terdaftar. Silakan masuk atau gunakan fitur lupa kata sandi.';
      }
      if (msg.contains('email not confirmed')) {
        return 'Alamat email belum dikonfirmasi. Silakan periksa kotak masuk email Anda.';
      }
      if (msg.contains('password should be at least')) {
        return 'Kata sandi terlalu pendek. Gunakan minimal 6 karakter.';
      }
      if (msg.contains('rate limit') || msg.contains('too many requests')) {
        return 'Terlalu banyak percobaan. Silakan tunggu beberapa saat lagi.';
      }
      return error.message;
    }

    if (error is PostgrestException) {
      final message = error.message.trim();
      if (message.isNotEmpty) {
        return message;
      }
      return 'Terjadi kendala saat memproses permintaan ke basis data.';
    }

    if (error is SocketException) {
      return 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.';
    }

    if (error is StateError) {
      return error.message;
    }

    final text = error.toString();
    if (text.toLowerCase().contains('socketexception') ||
        text.toLowerCase().contains('failed host lookup')) {
      return 'Koneksi internet bermasalah. Pastikan perangkat HP terhubung ke internet.';
    }
    return text.replaceFirst('Exception: ', '');
  }
}
