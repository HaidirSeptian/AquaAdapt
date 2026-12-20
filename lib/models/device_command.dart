import '../core/utils/json_parsers.dart';

/// Model untuk tabel `public.device_commands` (Antrean Perintah Remote App -> Jetson Nano).
class DeviceCommand {
  final int id;
  final String deviceId;
  final String? issuedBy;
  final String command; // 'START_AI_CYCLE' | 'MANUAL_FEED' | 'EMERGENCY_STOP' | 'RESET_EMERGENCY' | 'CALIBRATE_MOTOR' | 'SYNC_SCHEDULES'
  final Map<String, dynamic> payload;
  final String status; // 'PENDING' | 'EXECUTED' | 'FAILED' | 'EXPIRED'
  final DateTime createdAt;
  final DateTime? executedAt;

  const DeviceCommand({
    required this.id,
    required this.deviceId,
    this.issuedBy,
    required this.command,
    this.payload = const <String, dynamic>{},
    this.status = 'PENDING',
    required this.createdAt,
    this.executedAt,
  });

  bool get isPending => status == 'PENDING';
  bool get isExecuted => status == 'EXECUTED';
  bool get isFailed => status == 'FAILED' || status == 'EXPIRED';

  factory DeviceCommand.fromJson(Map<String, dynamic> json) {
    return DeviceCommand(
      id: PgJsonParsers.parseInt(json['id']),
      deviceId: PgJsonParsers.parseString(json['device_id']),
      issuedBy: PgJsonParsers.parseNullableString(json['issued_by']),
      command: PgJsonParsers.parseString(json['command']),
      payload: PgJsonParsers.parseJsonMap(json['payload']),
      status: PgJsonParsers.parseString(json['status'], fallback: 'PENDING'),
      createdAt: PgJsonParsers.parseDateTime(json['created_at']),
      executedAt: PgJsonParsers.parseNullableDateTime(json['executed_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'device_id': deviceId,
      'issued_by': issuedBy,
      'command': command,
      'payload': payload,
      'status': status,
      'created_at': createdAt.toUtc().toIso8601String(),
      'executed_at': executedAt?.toUtc().toIso8601String(),
    };
  }

  DeviceCommand copyWith({
    int? id,
    String? deviceId,
    Object? issuedBy = _sentinel,
    String? command,
    Map<String, dynamic>? payload,
    String? status,
    DateTime? createdAt,
    Object? executedAt = _sentinel,
  }) {
    return DeviceCommand(
      id: id ?? this.id,
      deviceId: deviceId ?? this.deviceId,
      issuedBy:
          identical(issuedBy, _sentinel) ? this.issuedBy : issuedBy as String?,
      command: command ?? this.command,
      payload: payload ?? this.payload,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      executedAt: identical(executedAt, _sentinel)
          ? this.executedAt
          : executedAt as DateTime?,
    );
  }

  static const Object _sentinel = Object();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DeviceCommand) return false;
    if (other.payload.length != payload.length) return false;
    for (final entry in payload.entries) {
      if (!other.payload.containsKey(entry.key) ||
          other.payload[entry.key] != entry.value) {
        return false;
      }
    }
    return other.id == id &&
        other.deviceId == deviceId &&
        other.issuedBy == issuedBy &&
        other.command == command &&
        other.status == status &&
        other.createdAt == createdAt &&
        other.executedAt == executedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        deviceId,
        issuedBy,
        command,
        status,
        createdAt,
        executedAt,
      );
}
