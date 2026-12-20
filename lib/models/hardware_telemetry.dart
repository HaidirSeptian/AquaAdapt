import '../core/utils/json_parsers.dart';

/// Model untuk tabel `public.hardware_telemetry` (Telemetri Perangkat Keras).
class HardwareTelemetry {
  final String deviceId;
  final double cpuTemp;
  final double gpuTemp;
  final double ramUsedGb;
  final double ramTotalGb;
  final double cameraFps;
  final String cameraResolution;
  final String cameraStatus;
  final double motorVoltage;
  final int motorRpm;
  final int motorLoadPct;
  final DateTime updatedAt;

  const HardwareTelemetry({
    required this.deviceId,
    this.cpuTemp = 0.0,
    this.gpuTemp = 0.0,
    this.ramUsedGb = 0.0,
    this.ramTotalGb = 4.0,
    this.cameraFps = 0.0,
    this.cameraResolution = '1920x1080',
    this.cameraStatus = 'OFFLINE',
    this.motorVoltage = 0.0,
    this.motorRpm = 0,
    this.motorLoadPct = 0,
    required this.updatedAt,
  });

  /// Persentase penggunaan RAM dalam rentang 0.0 hingga 1.0.
  double get ramUsagePercentage =>
      ramTotalGb > 0 ? (ramUsedGb / ramTotalGb).clamp(0.0, 1.0) : 0.0;

  factory HardwareTelemetry.fromJson(Map<String, dynamic> json) {
    return HardwareTelemetry(
      deviceId: PgJsonParsers.parseString(json['device_id']),
      cpuTemp: PgJsonParsers.parseDouble(json['cpu_temp']),
      gpuTemp: PgJsonParsers.parseDouble(json['gpu_temp']),
      ramUsedGb: PgJsonParsers.parseDouble(json['ram_used_gb']),
      ramTotalGb: PgJsonParsers.parseDouble(json['ram_total_gb'], fallback: 4.0),
      cameraFps: PgJsonParsers.parseDouble(json['camera_fps']),
      cameraResolution: PgJsonParsers.parseString(
        json['camera_resolution'],
        fallback: '1920x1080',
      ),
      cameraStatus: PgJsonParsers.parseString(
        json['camera_status'],
        fallback: 'OFFLINE',
      ),
      motorVoltage: PgJsonParsers.parseDouble(json['motor_voltage']),
      motorRpm: PgJsonParsers.parseInt(json['motor_rpm']),
      motorLoadPct: PgJsonParsers.parseInt(json['motor_load_pct']),
      updatedAt: PgJsonParsers.parseDateTime(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'device_id': deviceId,
      'cpu_temp': cpuTemp,
      'gpu_temp': gpuTemp,
      'ram_used_gb': ramUsedGb,
      'ram_total_gb': ramTotalGb,
      'camera_fps': cameraFps,
      'camera_resolution': cameraResolution,
      'camera_status': cameraStatus,
      'motor_voltage': motorVoltage,
      'motor_rpm': motorRpm,
      'motor_load_pct': motorLoadPct,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  HardwareTelemetry copyWith({
    String? deviceId,
    double? cpuTemp,
    double? gpuTemp,
    double? ramUsedGb,
    double? ramTotalGb,
    double? cameraFps,
    String? cameraResolution,
    String? cameraStatus,
    double? motorVoltage,
    int? motorRpm,
    int? motorLoadPct,
    DateTime? updatedAt,
  }) {
    return HardwareTelemetry(
      deviceId: deviceId ?? this.deviceId,
      cpuTemp: cpuTemp ?? this.cpuTemp,
      gpuTemp: gpuTemp ?? this.gpuTemp,
      ramUsedGb: ramUsedGb ?? this.ramUsedGb,
      ramTotalGb: ramTotalGb ?? this.ramTotalGb,
      cameraFps: cameraFps ?? this.cameraFps,
      cameraResolution: cameraResolution ?? this.cameraResolution,
      cameraStatus: cameraStatus ?? this.cameraStatus,
      motorVoltage: motorVoltage ?? this.motorVoltage,
      motorRpm: motorRpm ?? this.motorRpm,
      motorLoadPct: motorLoadPct ?? this.motorLoadPct,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HardwareTelemetry &&
        other.deviceId == deviceId &&
        other.cpuTemp == cpuTemp &&
        other.gpuTemp == gpuTemp &&
        other.ramUsedGb == ramUsedGb &&
        other.ramTotalGb == ramTotalGb &&
        other.cameraFps == cameraFps &&
        other.cameraResolution == cameraResolution &&
        other.cameraStatus == cameraStatus &&
        other.motorVoltage == motorVoltage &&
        other.motorRpm == motorRpm &&
        other.motorLoadPct == motorLoadPct &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
        deviceId,
        cpuTemp,
        gpuTemp,
        ramUsedGb,
        ramTotalGb,
        cameraFps,
        cameraResolution,
        cameraStatus,
        motorVoltage,
        motorRpm,
        motorLoadPct,
        updatedAt,
      );
}
