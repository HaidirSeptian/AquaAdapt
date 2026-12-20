import '../core/utils/json_parsers.dart';

/// Model untuk tabel `public.devices` (1 Baris = 1 Unit Fisik AquaAdapt).
class AquaDevice {
  final String id;
  final String serialNumber;
  final String pairingPin;
  final String deviceSecret;
  final String? ownerId;
  final String pondName;
  final String fishType;
  final String firmwareVersion;

  // Status AI & Feeder Real-Time
  final String fishCondition; // 'FULL' | 'HUNGRY' | 'MONITORING' | 'STANDBY'
  final String feederStatus; // 'STANDBY' | 'FEEDING' | 'MONITORING' | 'EMERGENCY_STOP'
  final String aiDecision;
  final double aiConfidence;
  final String poolStatus;
  final int feedDensityPct;

  // Pengaturan & Kalibrasi per Alat
  final bool aiDetectionEnabled;
  final int dispenseDurationSec;
  final int monitorDurationSec;
  final int pwmIntensityPct;
  final double calibrationGramsPerSec;

  // Manajemen Stok Wadah Pakan (Ember)
  final int hopperCapacityGrams;
  final int hopperRemainingGrams;
  final int feedPricePerKg;

  // Sumber Kamera Real
  final String streamUrl;
  final String latestSnapshotUrl;
  final DateTime? snapshotUpdatedAt;

  // Heartbeat nyata dari Jetson Nano & metadata waktu
  final DateTime? lastHeartbeatAt;
  final DateTime? pairedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Counter evaluasi periodik agar Riverpod memancarkan pembaruan UI
  /// setiap kali timer evaluasi heartbeat berdetak.
  final int evaluationTick;

  const AquaDevice({
    required this.id,
    required this.serialNumber,
    this.pairingPin = '',
    this.deviceSecret = '',
    this.ownerId,
    this.pondName = 'Kolam Utama',
    this.fishType = 'Lele',
    this.firmwareVersion = 'v4.2.0-PROD',
    this.fishCondition = 'STANDBY',
    this.feederStatus = 'STANDBY',
    this.aiDecision = 'Menunggu siklus pemberian pakan',
    this.aiConfidence = 0.0,
    this.poolStatus = 'MENUNGGU DATA',
    this.feedDensityPct = 0,
    this.aiDetectionEnabled = true,
    this.dispenseDurationSec = 2,
    this.monitorDurationSec = 15,
    this.pwmIntensityPct = 80,
    this.calibrationGramsPerSec = 37.50,
    this.hopperCapacityGrams = 10000,
    this.hopperRemainingGrams = 10000,
    this.feedPricePerKg = 14000,
    this.streamUrl = '',
    this.latestSnapshotUrl = '',
    this.snapshotUpdatedAt,
    this.lastHeartbeatAt,
    this.pairedAt,
    required this.createdAt,
    required this.updatedAt,
    this.evaluationTick = 0,
  });

  /// Perangkat dianggap ONLINE hanya jika `lastHeartbeatAt` tidak null
  /// dan selisihnya dengan waktu sekarang <= 60 detik.
  bool get isOnline =>
      lastHeartbeatAt != null &&
      DateTime.now().difference(lastHeartbeatAt!).inSeconds <= 60;

  /// Estimasi berat pakan (gram) untuk satu kali lontaran sesuai kalibrasi.
  double get estimatedGramsPerDispense =>
      dispenseDurationSec * calibrationGramsPerSec;

  /// Persentase sisa pakan di ember dalam rentang 0.0 hingga 1.0.
  double get hopperPercentage => hopperCapacityGrams > 0
      ? (hopperRemainingGrams / hopperCapacityGrams).clamp(0.0, 1.0)
      : 0.0;

  /// True jika perangkat sedang berada pada status penghentian darurat.
  bool get isEmergencyStop => feederStatus == 'EMERGENCY_STOP';

  /// True jika URL snapshot terbaru tersedia dari perangkat.
  bool get hasSnapshot => latestSnapshotUrl.trim().isNotEmpty;

  /// True jika pengguna mengonfigurasi URL live stream kamera opsional.
  bool get hasStreamUrl => streamUrl.trim().isNotEmpty;

  factory AquaDevice.fromJson(Map<String, dynamic> json) {
    return AquaDevice(
      id: PgJsonParsers.parseString(json['id']),
      serialNumber: PgJsonParsers.parseString(json['serial_number']),
      pairingPin: PgJsonParsers.parseString(json['pairing_pin']),
      deviceSecret: PgJsonParsers.parseString(json['device_secret']),
      ownerId: PgJsonParsers.parseNullableString(json['owner_id']),
      pondName: PgJsonParsers.parseString(
        json['pond_name'],
        fallback: 'Kolam Utama',
      ),
      fishType: PgJsonParsers.parseString(
        json['fish_type'],
        fallback: 'Lele',
      ),
      firmwareVersion: PgJsonParsers.parseString(
        json['firmware_version'],
        fallback: 'v4.2.0-PROD',
      ),
      fishCondition: PgJsonParsers.parseString(
        json['fish_condition'],
        fallback: 'STANDBY',
      ),
      feederStatus: PgJsonParsers.parseString(
        json['feeder_status'],
        fallback: 'STANDBY',
      ),
      aiDecision: PgJsonParsers.parseString(
        json['ai_decision'],
        fallback: 'Menunggu siklus pemberian pakan',
      ),
      aiConfidence: PgJsonParsers.parseDouble(json['ai_confidence']),
      poolStatus: PgJsonParsers.parseString(
        json['pool_status'],
        fallback: 'MENUNGGU DATA',
      ),
      feedDensityPct: PgJsonParsers.parseInt(json['feed_density_pct']),
      aiDetectionEnabled: PgJsonParsers.parseBool(
        json['ai_detection_enabled'],
        fallback: true,
      ),
      dispenseDurationSec: PgJsonParsers.parseInt(
        json['dispense_duration_sec'],
        fallback: 2,
      ),
      monitorDurationSec: PgJsonParsers.parseInt(
        json['monitor_duration_sec'],
        fallback: 15,
      ),
      pwmIntensityPct: PgJsonParsers.parseInt(
        json['pwm_intensity_pct'],
        fallback: 80,
      ),
      calibrationGramsPerSec: PgJsonParsers.parseDouble(
        json['calibration_grams_per_sec'],
        fallback: 37.50,
      ),
      hopperCapacityGrams: PgJsonParsers.parseInt(
        json['hopper_capacity_grams'],
        fallback: 10000,
      ),
      hopperRemainingGrams: PgJsonParsers.parseInt(
        json['hopper_remaining_grams'],
        fallback: 10000,
      ),
      feedPricePerKg: PgJsonParsers.parseInt(
        json['feed_price_per_kg'],
        fallback: 14000,
      ),
      streamUrl: PgJsonParsers.parseString(json['stream_url']),
      latestSnapshotUrl: PgJsonParsers.parseString(json['latest_snapshot_url']),
      snapshotUpdatedAt: PgJsonParsers.parseNullableDateTime(
        json['snapshot_updated_at'],
      ),
      lastHeartbeatAt: PgJsonParsers.parseNullableDateTime(
        json['last_heartbeat_at'],
      ),
      pairedAt: PgJsonParsers.parseNullableDateTime(json['paired_at']),
      createdAt: PgJsonParsers.parseDateTime(json['created_at']),
      updatedAt: PgJsonParsers.parseDateTime(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'serial_number': serialNumber,
      'pairing_pin': pairingPin,
      'device_secret': deviceSecret,
      'owner_id': ownerId,
      'pond_name': pondName,
      'fish_type': fishType,
      'firmware_version': firmwareVersion,
      'fish_condition': fishCondition,
      'feeder_status': feederStatus,
      'ai_decision': aiDecision,
      'ai_confidence': aiConfidence,
      'pool_status': poolStatus,
      'feed_density_pct': feedDensityPct,
      'ai_detection_enabled': aiDetectionEnabled,
      'dispense_duration_sec': dispenseDurationSec,
      'monitor_duration_sec': monitorDurationSec,
      'pwm_intensity_pct': pwmIntensityPct,
      'calibration_grams_per_sec': calibrationGramsPerSec,
      'hopper_capacity_grams': hopperCapacityGrams,
      'hopper_remaining_grams': hopperRemainingGrams,
      'feed_price_per_kg': feedPricePerKg,
      'stream_url': streamUrl,
      'latest_snapshot_url': latestSnapshotUrl,
      'snapshot_updated_at': snapshotUpdatedAt?.toUtc().toIso8601String(),
      'last_heartbeat_at': lastHeartbeatAt?.toUtc().toIso8601String(),
      'paired_at': pairedAt?.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  AquaDevice withEvaluationTick(int tick) {
    if (tick == evaluationTick) return this;
    return copyWith(evaluationTick: tick);
  }

  AquaDevice copyWith({
    String? id,
    String? serialNumber,
    String? pairingPin,
    String? deviceSecret,
    Object? ownerId = _sentinel,
    String? pondName,
    String? fishType,
    String? firmwareVersion,
    String? fishCondition,
    String? feederStatus,
    String? aiDecision,
    double? aiConfidence,
    String? poolStatus,
    int? feedDensityPct,
    bool? aiDetectionEnabled,
    int? dispenseDurationSec,
    int? monitorDurationSec,
    int? pwmIntensityPct,
    double? calibrationGramsPerSec,
    int? hopperCapacityGrams,
    int? hopperRemainingGrams,
    int? feedPricePerKg,
    String? streamUrl,
    String? latestSnapshotUrl,
    Object? snapshotUpdatedAt = _sentinel,
    Object? lastHeartbeatAt = _sentinel,
    Object? pairedAt = _sentinel,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? evaluationTick,
  }) {
    return AquaDevice(
      id: id ?? this.id,
      serialNumber: serialNumber ?? this.serialNumber,
      pairingPin: pairingPin ?? this.pairingPin,
      deviceSecret: deviceSecret ?? this.deviceSecret,
      ownerId: identical(ownerId, _sentinel) ? this.ownerId : ownerId as String?,
      pondName: pondName ?? this.pondName,
      fishType: fishType ?? this.fishType,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      fishCondition: fishCondition ?? this.fishCondition,
      feederStatus: feederStatus ?? this.feederStatus,
      aiDecision: aiDecision ?? this.aiDecision,
      aiConfidence: aiConfidence ?? this.aiConfidence,
      poolStatus: poolStatus ?? this.poolStatus,
      feedDensityPct: feedDensityPct ?? this.feedDensityPct,
      aiDetectionEnabled: aiDetectionEnabled ?? this.aiDetectionEnabled,
      dispenseDurationSec: dispenseDurationSec ?? this.dispenseDurationSec,
      monitorDurationSec: monitorDurationSec ?? this.monitorDurationSec,
      pwmIntensityPct: pwmIntensityPct ?? this.pwmIntensityPct,
      calibrationGramsPerSec:
          calibrationGramsPerSec ?? this.calibrationGramsPerSec,
      hopperCapacityGrams: hopperCapacityGrams ?? this.hopperCapacityGrams,
      hopperRemainingGrams: hopperRemainingGrams ?? this.hopperRemainingGrams,
      feedPricePerKg: feedPricePerKg ?? this.feedPricePerKg,
      streamUrl: streamUrl ?? this.streamUrl,
      latestSnapshotUrl: latestSnapshotUrl ?? this.latestSnapshotUrl,
      snapshotUpdatedAt: identical(snapshotUpdatedAt, _sentinel)
          ? this.snapshotUpdatedAt
          : snapshotUpdatedAt as DateTime?,
      lastHeartbeatAt: identical(lastHeartbeatAt, _sentinel)
          ? this.lastHeartbeatAt
          : lastHeartbeatAt as DateTime?,
      pairedAt: identical(pairedAt, _sentinel)
          ? this.pairedAt
          : pairedAt as DateTime?,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      evaluationTick: evaluationTick ?? this.evaluationTick,
    );
  }

  static const Object _sentinel = Object();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AquaDevice &&
        other.id == id &&
        other.serialNumber == serialNumber &&
        other.pairingPin == pairingPin &&
        other.deviceSecret == deviceSecret &&
        other.ownerId == ownerId &&
        other.pondName == pondName &&
        other.fishType == fishType &&
        other.firmwareVersion == firmwareVersion &&
        other.fishCondition == fishCondition &&
        other.feederStatus == feederStatus &&
        other.aiDecision == aiDecision &&
        other.aiConfidence == aiConfidence &&
        other.poolStatus == poolStatus &&
        other.feedDensityPct == feedDensityPct &&
        other.aiDetectionEnabled == aiDetectionEnabled &&
        other.dispenseDurationSec == dispenseDurationSec &&
        other.monitorDurationSec == monitorDurationSec &&
        other.pwmIntensityPct == pwmIntensityPct &&
        other.calibrationGramsPerSec == calibrationGramsPerSec &&
        other.hopperCapacityGrams == hopperCapacityGrams &&
        other.hopperRemainingGrams == hopperRemainingGrams &&
        other.feedPricePerKg == feedPricePerKg &&
        other.streamUrl == streamUrl &&
        other.latestSnapshotUrl == latestSnapshotUrl &&
        other.snapshotUpdatedAt == snapshotUpdatedAt &&
        other.lastHeartbeatAt == lastHeartbeatAt &&
        other.pairedAt == pairedAt &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.evaluationTick == evaluationTick;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        id,
        serialNumber,
        pairingPin,
        deviceSecret,
        ownerId,
        pondName,
        fishType,
        firmwareVersion,
        fishCondition,
        feederStatus,
        aiDecision,
        aiConfidence,
        poolStatus,
        feedDensityPct,
        aiDetectionEnabled,
        dispenseDurationSec,
        monitorDurationSec,
        pwmIntensityPct,
        calibrationGramsPerSec,
        hopperCapacityGrams,
        hopperRemainingGrams,
        feedPricePerKg,
        streamUrl,
        latestSnapshotUrl,
        snapshotUpdatedAt,
        lastHeartbeatAt,
        pairedAt,
        createdAt,
        updatedAt,
        evaluationTick,
      ]);
}
