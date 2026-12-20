import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/aqua_device.dart';
import '../models/device_command.dart';
import '../models/feeding_log.dart';
import '../models/feeding_schedule.dart';
import '../models/hardware_telemetry.dart';
import '../models/terminal_log.dart';

/// Jenis perintah remote standar yang dikenali agen Jetson Nano.
class AquaCommands {
  const AquaCommands._();

  static const String startAiCycle = 'START_AI_CYCLE';
  static const String manualFeed = 'MANUAL_FEED';
  static const String emergencyStop = 'EMERGENCY_STOP';
  static const String resetEmergency = 'RESET_EMERGENCY';
  static const String calibrateMotor = 'CALIBRATE_MOTOR';
  static const String syncSchedules = 'SYNC_SCHEDULES';
}

/// Repository multi-tenant untuk perangkat fisik AquaAdapt, stream Realtime,
/// pemanggilan RPC terproteksi, dan pengiriman perintah ke Jetson Nano.
class DeviceRepository {
  final SupabaseClient _client;

  const DeviceRepository(this._client);

  // ===========================================================================
  // REALTIME STREAMS (STRICT MULTI-TENANT & DEVICE-SCOPED)
  // ===========================================================================

  /// Stream real-time seluruh perangkat (`devices`) milik pengguna saat ini.
  Stream<List<AquaDevice>> watchUserDevices({String? ownerId}) {
    final uid = ownerId ?? _client.auth.currentUser?.id;
    if (uid == null || uid.trim().isEmpty) {
      return Stream<List<AquaDevice>>.value(const <AquaDevice>[]);
    }

    return _client
        .from('devices')
        .stream(primaryKey: const <String>['id'])
        .eq('owner_id', uid.trim())
        .order('created_at', ascending: true)
        .map(
          (rows) => rows.map(AquaDevice.fromJson).toList(growable: false),
        );
  }

  /// Stream real-time telemetri perangkat keras (`hardware_telemetry`) per `deviceId`.
  Stream<HardwareTelemetry?> watchHardwareTelemetry(String deviceId) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) {
      return Stream<HardwareTelemetry?>.value(null);
    }

    return _client
        .from('hardware_telemetry')
        .stream(primaryKey: const <String>['device_id'])
        .eq('device_id', trimmed)
        .map((rows) {
          if (rows.isEmpty) return null;
          return HardwareTelemetry.fromJson(rows.first);
        });
  }

  /// Stream real-time jadwal pemberian pakan (`feeding_schedules`) per `deviceId`.
  Stream<List<FeedingSchedule>> watchFeedingSchedules(String deviceId) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) {
      return Stream<List<FeedingSchedule>>.value(const <FeedingSchedule>[]);
    }

    return _client
        .from('feeding_schedules')
        .stream(primaryKey: const <String>['id'])
        .eq('device_id', trimmed)
        .order('schedule_time', ascending: true)
        .map(
          (rows) => rows.map(FeedingSchedule.fromJson).toList(growable: false),
        );
  }

  /// Stream real-time riwayat pemberian pakan (`feeding_logs`) terbaru per `deviceId`.
  Stream<List<FeedingLog>> watchFeedingLogs(
    String deviceId, {
    int limit = 300,
  }) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) {
      return Stream<List<FeedingLog>>.value(const <FeedingLog>[]);
    }

    return _client
        .from('feeding_logs')
        .stream(primaryKey: const <String>['id'])
        .eq('device_id', trimmed)
        .order('recorded_at', ascending: false)
        .limit(limit)
        .map(
          (rows) => rows.map(FeedingLog.fromJson).toList(growable: false),
        );
  }

  /// Stream real-time log terminal kesehatan sistem (`terminal_logs`) terbaru per `deviceId`.
  Stream<List<TerminalLog>> watchTerminalLogs(
    String deviceId, {
    int limit = 100,
  }) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) {
      return Stream<List<TerminalLog>>.value(const <TerminalLog>[]);
    }

    return _client
        .from('terminal_logs')
        .stream(primaryKey: const <String>['id'])
        .eq('device_id', trimmed)
        .order('created_at', ascending: false)
        .limit(limit)
        .map(
          (rows) => rows.map(TerminalLog.fromJson).toList(growable: false),
        );
  }

  /// Stream real-time antrean perintah (`device_commands`) terbaru per `deviceId`.
  Stream<List<DeviceCommand>> watchDeviceCommands(
    String deviceId, {
    int limit = 25,
  }) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) {
      return Stream<List<DeviceCommand>>.value(const <DeviceCommand>[]);
    }

    return _client
        .from('device_commands')
        .stream(primaryKey: const <String>['id'])
        .eq('device_id', trimmed)
        .order('created_at', ascending: false)
        .limit(limit)
        .map(
          (rows) => rows.map(DeviceCommand.fromJson).toList(growable: false),
        );
  }

  // ===========================================================================
  // SUPABASE RPC CALLS
  // ===========================================================================

  /// Menautkan unit fisik baru ke akun pembudidaya menggunakan Nomor Seri + PIN 6 digit.
  /// Mengembalikan UUID perangkat yang berhasil diklaim.
  Future<String> claimDevice({
    required String serialNumber,
    required String pin,
    required String pondName,
    String fishType = 'Lele',
  }) async {
    final response = await _client.rpc<dynamic>(
      'claim_device',
      params: <String, dynamic>{
        'p_serial': serialNumber.trim().toUpperCase(),
        'p_pin': pin.trim(),
        'p_pond_name': pondName.trim(),
        'p_fish_type': fishType.trim(),
      },
    );

    final deviceId = response?.toString().trim() ?? '';
    if (deviceId.isEmpty) {
      throw StateError('Gagal menautkan perangkat: ID perangkat kosong.');
    }
    return deviceId;
  }

  /// Melepas tautan kepemilikan perangkat dari akun pembudidaya saat ini.
  Future<void> unpairDevice(String deviceId) async {
    await _client.rpc<void>(
      'unpair_device',
      params: <String, dynamic>{
        'p_device_id': deviceId.trim(),
      },
    );
  }

  /// Memperbarui sisa stok pakan di dalam wadah/ember (dalam gram).
  Future<void> refillHopper({
    required String deviceId,
    required int grams,
  }) async {
    if (grams < 0) {
      throw ArgumentError.value(
        grams,
        'grams',
        'Berat pakan tidak boleh bernilai negatif.',
      );
    }

    await _client.rpc<void>(
      'refill_hopper',
      params: <String, dynamic>{
        'p_device_id': deviceId.trim(),
        'p_grams': grams,
      },
    );
  }

  // ===========================================================================
  // WRITE OPERATIONS (COMMANDS, CONFIG, SCHEDULES, TERMINAL)
  // ===========================================================================

  /// Mengirim perintah remote ke antrean `device_commands` untuk dieksekusi Jetson Nano.
  Future<DeviceCommand> sendCommand(
    String deviceId,
    String command, [
    Map<String, dynamic> payload = const <String, dynamic>{},
  ]) async {
    final uid = _client.auth.currentUser?.id;
    final inserted = await _client
        .from('device_commands')
        .insert(<String, dynamic>{
          'device_id': deviceId.trim(),
          'issued_by': ?uid,
          'command': command.trim(),
          'payload': payload,
          'status': 'PENDING',
        })
        .select()
        .single();

    return DeviceCommand.fromJson(inserted);
  }

  /// Memperbarui parameter operasional, kalibrasi, atau identitas unit perangkat.
  Future<AquaDevice> updateDeviceConfig(
    String deviceId, {
    String? pondName,
    String? fishType,
    bool? aiDetectionEnabled,
    int? dispenseDurationSec,
    int? monitorDurationSec,
    int? pwmIntensityPct,
    double? calibrationGramsPerSec,
    int? hopperCapacityGrams,
    int? feedPricePerKg,
    String? streamUrl,
    bool syncDevice = false,
  }) async {
    final updates = <String, dynamic>{
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (pondName != null) {
      updates['pond_name'] = pondName.trim();
    }
    if (fishType != null) {
      updates['fish_type'] = fishType.trim();
    }
    if (aiDetectionEnabled != null) {
      updates['ai_detection_enabled'] = aiDetectionEnabled;
    }
    if (dispenseDurationSec != null) {
      updates['dispense_duration_sec'] = dispenseDurationSec.clamp(1, 30);
    }
    if (monitorDurationSec != null) {
      updates['monitor_duration_sec'] = monitorDurationSec.clamp(5, 120);
    }
    if (pwmIntensityPct != null) {
      updates['pwm_intensity_pct'] = pwmIntensityPct.clamp(20, 100);
    }
    if (calibrationGramsPerSec != null && calibrationGramsPerSec > 0) {
      updates['calibration_grams_per_sec'] = calibrationGramsPerSec;
    }
    if (hopperCapacityGrams != null && hopperCapacityGrams > 0) {
      updates['hopper_capacity_grams'] = hopperCapacityGrams;
    }
    if (feedPricePerKg != null && feedPricePerKg >= 0) {
      updates['feed_price_per_kg'] = feedPricePerKg;
    }
    if (streamUrl != null) {
      updates['stream_url'] = streamUrl.trim();
    }

    final updated = await _client
        .from('devices')
        .update(updates)
        .eq('id', deviceId.trim())
        .select()
        .single();

    if (syncDevice) {
      await sendCommand(deviceId, AquaCommands.syncSchedules);
    }

    return AquaDevice.fromJson(updated);
  }

  /// Menambahkan protokol jadwal pemberian pakan baru dan memicu sinkronisasi ke alat.
  Future<FeedingSchedule> createSchedule({
    required String deviceId,
    required String protocolCode,
    required String scheduleTime,
    required String scheduleType,
    List<String> daysOfWeek = FeedingSchedule.allDays,
    int durationSec = 2,
    String status = 'ONLINE',
    bool isActive = true,
    bool triggerSync = true,
  }) async {
    final inserted = await _client
        .from('feeding_schedules')
        .insert(<String, dynamic>{
          'device_id': deviceId.trim(),
          'protocol_code': protocolCode.trim(),
          'schedule_time': scheduleTime.trim(),
          'schedule_type': scheduleType.trim(),
          'days_of_week': daysOfWeek,
          'duration_sec': durationSec.clamp(1, 30),
          'status': status.trim(),
          'is_active': isActive,
        })
        .select()
        .single();

    if (triggerSync) {
      await sendCommand(deviceId, AquaCommands.syncSchedules);
    }

    return FeedingSchedule.fromJson(inserted);
  }

  /// Memperbarui protokol jadwal pemberian pakan yang sudah ada dan memicu sinkronisasi.
  Future<FeedingSchedule> updateSchedule({
    required int scheduleId,
    required String deviceId,
    String? protocolCode,
    String? scheduleTime,
    String? scheduleType,
    List<String>? daysOfWeek,
    int? durationSec,
    String? status,
    bool? isActive,
    bool triggerSync = true,
  }) async {
    final updates = <String, dynamic>{};
    if (protocolCode != null) updates['protocol_code'] = protocolCode.trim();
    if (scheduleTime != null) updates['schedule_time'] = scheduleTime.trim();
    if (scheduleType != null) updates['schedule_type'] = scheduleType.trim();
    if (daysOfWeek != null) updates['days_of_week'] = daysOfWeek;
    if (durationSec != null) {
      updates['duration_sec'] = durationSec.clamp(1, 30);
    }
    if (status != null) updates['status'] = status.trim();
    if (isActive != null) updates['is_active'] = isActive;

    final updated = await _client
        .from('feeding_schedules')
        .update(updates)
        .eq('id', scheduleId)
        .eq('device_id', deviceId.trim())
        .select()
        .single();

    if (triggerSync) {
      await sendCommand(deviceId, AquaCommands.syncSchedules);
    }

    return FeedingSchedule.fromJson(updated);
  }

  /// Menghapus protokol jadwal berdasarkan ID dan memicu sinkronisasi ke alat.
  Future<void> deleteSchedule({
    required int scheduleId,
    required String deviceId,
    bool triggerSync = true,
  }) async {
    await _client
        .from('feeding_schedules')
        .delete()
        .eq('id', scheduleId)
        .eq('device_id', deviceId.trim());

    if (triggerSync) {
      await sendCommand(deviceId, AquaCommands.syncSchedules);
    }
  }

  /// Menghapus seluruh entri terminal log kesehatan sistem milik perangkat tertentu.
  Future<void> clearTerminalLogs(String deviceId) async {
    await _client
        .from('terminal_logs')
        .delete()
        .eq('device_id', deviceId.trim());
  }
}
