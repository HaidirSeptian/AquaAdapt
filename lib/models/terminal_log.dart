import '../core/utils/json_parsers.dart';

/// Model untuk tabel `public.terminal_logs` (Terminal Log Kesehatan Sistem).
class TerminalLog {
  final int id;
  final String deviceId;
  final String level; // 'INFO' | 'PERINGATAN' | 'DARURAT'
  final String message;
  final DateTime createdAt;

  const TerminalLog({
    required this.id,
    required this.deviceId,
    this.level = 'INFO',
    required this.message,
    required this.createdAt,
  });

  factory TerminalLog.fromJson(Map<String, dynamic> json) {
    return TerminalLog(
      id: PgJsonParsers.parseInt(json['id']),
      deviceId: PgJsonParsers.parseString(json['device_id']),
      level: PgJsonParsers.parseString(json['level'], fallback: 'INFO'),
      message: PgJsonParsers.parseString(json['message']),
      createdAt: PgJsonParsers.parseDateTime(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'device_id': deviceId,
      'level': level,
      'message': message,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  TerminalLog copyWith({
    int? id,
    String? deviceId,
    String? level,
    String? message,
    DateTime? createdAt,
  }) {
    return TerminalLog(
      id: id ?? this.id,
      deviceId: deviceId ?? this.deviceId,
      level: level ?? this.level,
      message: message ?? this.message,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TerminalLog &&
        other.id == id &&
        other.deviceId == deviceId &&
        other.level == level &&
        other.message == message &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, deviceId, level, message, createdAt);
}
