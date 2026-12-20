import 'dart:convert';

/// Utilitas parsing JSON ketat dan aman untuk tipe data PostgreSQL / PostgREST / Realtime.
/// Menangani perbedaan serialisasi seperti NUMERIC yang dikirim sebagai String atau num.
class PgJsonParsers {
  const PgJsonParsers._();

  static int parseInt(Object? value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return fallback;
      return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.toInt() ?? fallback;
    }
    return fallback;
  }

  static double parseDouble(Object? value, {double fallback = 0.0}) {
    if (value == null) return fallback;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return fallback;
      return double.tryParse(trimmed) ?? fallback;
    }
    return fallback;
  }

  static bool parseBool(Object? value, {bool fallback = false}) {
    if (value == null) return fallback;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true' || lower == 't' || lower == '1') return true;
      if (lower == 'false' || lower == 'f' || lower == '0') return false;
    }
    return fallback;
  }

  static String parseString(Object? value, {String fallback = ''}) {
    if (value == null) return fallback;
    if (value is String) return value;
    return value.toString();
  }

  static String? parseNullableString(Object? value) {
    if (value == null) return null;
    if (value is String) return value;
    return value.toString();
  }

  static DateTime parseDateTime(Object? value, {DateTime? fallback}) {
    final parsed = parseNullableDateTime(value);
    if (parsed != null) return parsed;
    return fallback ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  static DateTime? parseNullableDateTime(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return null;
      return DateTime.tryParse(trimmed);
    }
    return null;
  }

  static List<String> parseStringList(
    Object? value, {
    List<String> fallback = const <String>[],
  }) {
    if (value == null) return List<String>.from(fallback);
    if (value is List) {
      return value.map((e) => e.toString()).toList(growable: false);
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return List<String>.from(fallback);
      if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            return decoded.map((e) => e.toString()).toList(growable: false);
          }
        } catch (_) {
          // Fallback ke parsing array PostgreSQL di bawah jika bukan JSON array
        }
      }
      // Mendukung literal array PostgreSQL seperti {SEN,SEL,RAB}
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        final inner = trimmed.substring(1, trimmed.length - 1).trim();
        if (inner.isEmpty) return const <String>[];
        return inner
            .split(',')
            .map((s) => s.trim().replaceAll('"', ''))
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
      }
    }
    return List<String>.from(fallback);
  }

  static Map<String, dynamic> parseJsonMap(Object? value) {
    if (value == null) return const <String, dynamic>{};
    if (value is Map<String, dynamic>) return Map<String, dynamic>.from(value);
    if (value is Map) {
      return value.map((key, val) => MapEntry(key.toString(), val));
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return const <String, dynamic>{};
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) {
          return decoded.map((key, val) => MapEntry(key.toString(), val));
        }
      } catch (_) {
        return const <String, dynamic>{};
      }
    }
    return const <String, dynamic>{};
  }
}
