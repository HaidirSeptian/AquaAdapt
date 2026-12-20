import '../core/utils/json_parsers.dart';

/// Model untuk tabel `public.feeding_schedules` (Protokol Penjadwalan).
class FeedingSchedule {
  static const List<String> allDays = <String>[
    'SEN',
    'SEL',
    'RAB',
    'KAM',
    'JUM',
    'SAB',
    'MIN',
  ];

  final int id;
  final String deviceId;
  final String protocolCode;
  final String scheduleTime; // 'HH:mm' WIB
  final String scheduleType; // 'Interval Tetap' | 'Berbasis AI' | 'Perawatan Sistem'
  final List<String> daysOfWeek;
  final int durationSec;
  final String status; // 'ONLINE' | 'SIAGA'
  final bool isActive;
  final DateTime createdAt;

  const FeedingSchedule({
    required this.id,
    required this.deviceId,
    required this.protocolCode,
    required this.scheduleTime,
    required this.scheduleType,
    this.daysOfWeek = allDays,
    this.durationSec = 2,
    this.status = 'ONLINE',
    this.isActive = true,
    required this.createdAt,
  });

  factory FeedingSchedule.fromJson(Map<String, dynamic> json) {
    return FeedingSchedule(
      id: PgJsonParsers.parseInt(json['id']),
      deviceId: PgJsonParsers.parseString(json['device_id']),
      protocolCode: PgJsonParsers.parseString(json['protocol_code']),
      scheduleTime: PgJsonParsers.parseString(json['schedule_time']),
      scheduleType: PgJsonParsers.parseString(json['schedule_type']),
      daysOfWeek: PgJsonParsers.parseStringList(
        json['days_of_week'],
        fallback: allDays,
      ),
      durationSec: PgJsonParsers.parseInt(json['duration_sec'], fallback: 2),
      status: PgJsonParsers.parseString(json['status'], fallback: 'ONLINE'),
      isActive: PgJsonParsers.parseBool(json['is_active'], fallback: true),
      createdAt: PgJsonParsers.parseDateTime(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'device_id': deviceId,
      'protocol_code': protocolCode,
      'schedule_time': scheduleTime,
      'schedule_type': scheduleType,
      'days_of_week': daysOfWeek,
      'duration_sec': durationSec,
      'status': status,
      'is_active': isActive,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  /// Payload untuk operasi INSERT ke PostgREST (tanpa `id` & `created_at`).
  Map<String, dynamic> toInsertJson() {
    return <String, dynamic>{
      'device_id': deviceId,
      'protocol_code': protocolCode,
      'schedule_time': scheduleTime,
      'schedule_type': scheduleType,
      'days_of_week': daysOfWeek,
      'duration_sec': durationSec,
      'status': status,
      'is_active': isActive,
    };
  }

  FeedingSchedule copyWith({
    int? id,
    String? deviceId,
    String? protocolCode,
    String? scheduleTime,
    String? scheduleType,
    List<String>? daysOfWeek,
    int? durationSec,
    String? status,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return FeedingSchedule(
      id: id ?? this.id,
      deviceId: deviceId ?? this.deviceId,
      protocolCode: protocolCode ?? this.protocolCode,
      scheduleTime: scheduleTime ?? this.scheduleTime,
      scheduleType: scheduleType ?? this.scheduleType,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
      durationSec: durationSec ?? this.durationSec,
      status: status ?? this.status,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FeedingSchedule) return false;
    if (other.daysOfWeek.length != daysOfWeek.length) return false;
    for (var i = 0; i < daysOfWeek.length; i++) {
      if (other.daysOfWeek[i] != daysOfWeek[i]) return false;
    }
    return other.id == id &&
        other.deviceId == deviceId &&
        other.protocolCode == protocolCode &&
        other.scheduleTime == scheduleTime &&
        other.scheduleType == scheduleType &&
        other.durationSec == durationSec &&
        other.status == status &&
        other.isActive == isActive &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        deviceId,
        protocolCode,
        scheduleTime,
        scheduleType,
        Object.hashAll(daysOfWeek),
        durationSec,
        status,
        isActive,
        createdAt,
      );
}
