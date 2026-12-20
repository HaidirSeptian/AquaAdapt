import '../core/utils/json_parsers.dart';

/// Model untuk tabel `public.feeding_logs` (Riwayat Pemberian Pakan).
class FeedingLog {
  final int id;
  final String deviceId;
  final DateTime recordedAt;
  final String triggerSource; // 'SCHEDULE' | 'MANUAL' | 'REMOTE_AI'
  final String aiDecision; // 'Hungry' | 'FULL'
  final String motorStatus; // 'ON' | 'OFF'
  final int feedGrams;
  final int cycleLoops;
  final double aiAccuracy;
  final String summaryFlow;
  final String snapshotUrl;

  const FeedingLog({
    required this.id,
    required this.deviceId,
    required this.recordedAt,
    this.triggerSource = 'SCHEDULE',
    required this.aiDecision,
    required this.motorStatus,
    this.feedGrams = 0,
    this.cycleLoops = 1,
    this.aiAccuracy = 0.0,
    this.summaryFlow = 'Hungry → Feeding → Full',
    this.snapshotUrl = '',
  });

  /// Menghitung estimasi biaya pakan (Rupiah) dari gram aktual dan harga per kg.
  double estimatedCostRupiah(int feedPricePerKg) =>
      (feedGrams / 1000.0) * feedPricePerKg;

  factory FeedingLog.fromJson(Map<String, dynamic> json) {
    return FeedingLog(
      id: PgJsonParsers.parseInt(json['id']),
      deviceId: PgJsonParsers.parseString(json['device_id']),
      recordedAt: PgJsonParsers.parseDateTime(json['recorded_at']),
      triggerSource: PgJsonParsers.parseString(
        json['trigger_source'],
        fallback: 'SCHEDULE',
      ),
      aiDecision: PgJsonParsers.parseString(json['ai_decision']),
      motorStatus: PgJsonParsers.parseString(json['motor_status']),
      feedGrams: PgJsonParsers.parseInt(json['feed_grams']),
      cycleLoops: PgJsonParsers.parseInt(json['cycle_loops'], fallback: 1),
      aiAccuracy: PgJsonParsers.parseDouble(json['ai_accuracy']),
      summaryFlow: PgJsonParsers.parseString(
        json['summary_flow'],
        fallback: 'Hungry → Feeding → Full',
      ),
      snapshotUrl: PgJsonParsers.parseString(json['snapshot_url']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'device_id': deviceId,
      'recorded_at': recordedAt.toUtc().toIso8601String(),
      'trigger_source': triggerSource,
      'ai_decision': aiDecision,
      'motor_status': motorStatus,
      'feed_grams': feedGrams,
      'cycle_loops': cycleLoops,
      'ai_accuracy': aiAccuracy,
      'summary_flow': summaryFlow,
      'snapshot_url': snapshotUrl,
    };
  }

  FeedingLog copyWith({
    int? id,
    String? deviceId,
    DateTime? recordedAt,
    String? triggerSource,
    String? aiDecision,
    String? motorStatus,
    int? feedGrams,
    int? cycleLoops,
    double? aiAccuracy,
    String? summaryFlow,
    String? snapshotUrl,
  }) {
    return FeedingLog(
      id: id ?? this.id,
      deviceId: deviceId ?? this.deviceId,
      recordedAt: recordedAt ?? this.recordedAt,
      triggerSource: triggerSource ?? this.triggerSource,
      aiDecision: aiDecision ?? this.aiDecision,
      motorStatus: motorStatus ?? this.motorStatus,
      feedGrams: feedGrams ?? this.feedGrams,
      cycleLoops: cycleLoops ?? this.cycleLoops,
      aiAccuracy: aiAccuracy ?? this.aiAccuracy,
      summaryFlow: summaryFlow ?? this.summaryFlow,
      snapshotUrl: snapshotUrl ?? this.snapshotUrl,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FeedingLog &&
        other.id == id &&
        other.deviceId == deviceId &&
        other.recordedAt == recordedAt &&
        other.triggerSource == triggerSource &&
        other.aiDecision == aiDecision &&
        other.motorStatus == motorStatus &&
        other.feedGrams == feedGrams &&
        other.cycleLoops == cycleLoops &&
        other.aiAccuracy == aiAccuracy &&
        other.summaryFlow == summaryFlow &&
        other.snapshotUrl == snapshotUrl;
  }

  @override
  int get hashCode => Object.hash(
        id,
        deviceId,
        recordedAt,
        triggerSource,
        aiDecision,
        motorStatus,
        feedGrams,
        cycleLoops,
        aiAccuracy,
        summaryFlow,
        snapshotUrl,
      );
}
