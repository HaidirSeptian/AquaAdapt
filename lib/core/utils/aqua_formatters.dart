import 'package:intl/intl.dart';

/// Utilitas pemformatan tanggal/waktu WIB, berat pakan, dan mata uang Rupiah.
class AquaFormatters {
  const AquaFormatters._();

  static final NumberFormat _rupiahFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _decimalFormatter = NumberFormat('#,##0.##', 'id_ID');

  /// Mengonversi `DateTime` apa pun menjadi zona Waktu Indonesia Barat (UTC+7).
  static DateTime toWib(DateTime dateTime) {
    return dateTime.toUtc().add(const Duration(hours: 7));
  }

  /// Format jam `HH:mm WIB`.
  static String formatTimeWib(DateTime dateTime) {
    final wib = toWib(dateTime);
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$hh:$mm WIB';
  }

  /// Format jam lengkap `HH:mm:ss WIB`.
  static String formatFullTimeWib(DateTime dateTime) {
    final wib = toWib(dateTime);
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    final ss = wib.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss WIB';
  }

  /// Format tanggal dan waktu ringkas `dd/MM/yyyy HH:mm WIB`.
  static String formatDateTimeWib(DateTime dateTime) {
    final wib = toWib(dateTime);
    final dd = wib.day.toString().padLeft(2, '0');
    final mo = wib.month.toString().padLeft(2, '0');
    final yyyy = wib.year.toString();
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$dd/$mo/$yyyy $hh:$mm WIB';
  }

  /// Format selisih waktu relatif dalam Bahasa Indonesia untuk status Heartbeat.
  static String formatRelativeWib(DateTime? timestamp) {
    if (timestamp == null) {
      return 'Belum pernah terhubung';
    }
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 5) {
      return 'Baru saja';
    }
    if (diff.inSeconds < 60) {
      return '${diff.inSeconds} detik lalu';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes} menit lalu (${formatTimeWib(timestamp)})';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours} jam lalu (${formatTimeWib(timestamp)})';
    }
    return formatDateTimeWib(timestamp);
  }

  /// Memformat berat gram menjadi `g` (< 1000g) atau `kg` (>= 1000g).
  static String formatWeightGrams(num grams) {
    if (grams.abs() >= 1000) {
      final kg = grams / 1000.0;
      return '${_decimalFormatter.format(kg)} kg';
    }
    return '${_decimalFormatter.format(grams)} g';
  }

  /// Memformat nominal angka ke Rupiah standar (misal `Rp 60.900`).
  static String formatRupiah(num amount) {
    return _rupiahFormatter.format(amount.round());
  }
}
