import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../models/aqua_device.dart';
import '../models/device_command.dart';
import '../models/feeding_log.dart';
import '../models/feeding_schedule.dart';
import '../models/hardware_telemetry.dart';
import '../models/terminal_log.dart';
import '../models/user_profile.dart';
import '../repositories/auth_repository.dart';
import '../repositories/device_repository.dart';

// =============================================================================
// INFRASTRUCTURE & REPOSITORY PROVIDERS
// =============================================================================

/// Instance `SharedPreferences` yang di-override pada `main.dart`
/// khusus untuk menyimpan `selected_device_id` terakhir pembudidaya.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

/// Instance `SupabaseClient` produksi aktif.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return SupabaseConfig.client;
});

/// Provider `AuthRepository` multi-tenant.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(supabaseClientProvider));
});

/// Provider `DeviceRepository` multi-tenant.
final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  return DeviceRepository(ref.watch(supabaseClientProvider));
});

// =============================================================================
// AUTHENTICATION & USER PROFILE PROVIDERS
// =============================================================================

/// Stream perubahan sesi autentikasi Supabase secara real-time.
final authStateProvider = StreamProvider<AuthState>((ref) {
  if (!SupabaseConfig.isInitialized) {
    return const Stream<AuthState>.empty();
  }
  return ref.watch(authRepositoryProvider).authStateChanges;
});

/// Objek `User` yang sedang login saat ini (`null` jika belum login).
final currentUserProvider = Provider<User?>((ref) {
  if (!SupabaseConfig.isInitialized) {
    return null;
  }
  final authAsync = ref.watch(authStateProvider);
  if (authAsync.hasValue) {
    return authAsync.value?.session?.user;
  }
  return ref.watch(authRepositoryProvider).currentUser;
});

/// UUID pengguna yang sedang terautentikasi saat ini.
final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(currentUserProvider)?.id;
});

/// Stream profil pembudidaya (`public.profiles`) milik pengguna aktif.
final userProfileProvider = StreamProvider.autoDispose<UserProfile?>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null || userId.isEmpty || !SupabaseConfig.isInitialized) {
    return Stream<UserProfile?>.value(null);
  }
  return ref.watch(authRepositoryProvider).watchProfile(userId);
});

// =============================================================================
// HEARTBEAT PERIODIC EVALUATOR & MULTI-POND DEVICE PROVIDERS
// =============================================================================

/// Ticker evaluasi periodik setiap 10 detik menggunakan `Timer.periodic`
/// untuk memicu evaluasi ulang status `AquaDevice.isOnline` dan teks waktu
/// relatif tanpa menunggu event baru dari database.
final heartbeatTickerProvider = StreamProvider<int>((ref) {
  final controller = StreamController<int>();
  var tick = 0;
  controller.add(tick);

  final timer = Timer.periodic(const Duration(seconds: 10), (_) {
    tick++;
    if (!controller.isClosed) {
      controller.add(tick);
    }
  });

  ref.onDispose(() {
    timer.cancel();
    controller.close();
  });

  return controller.stream;
});

/// Stream real-time seluruh perangkat milik pembudidaya saat ini,
/// dikombinasikan dengan `Timer.periodic` 10 detik agar perangkat yang mati
/// otomatis berubah status ke `OFFLINE` di layar tepat waktu.
final userDevicesProvider = StreamProvider<List<AquaDevice>>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null || userId.isEmpty || !SupabaseConfig.isInitialized) {
    return Stream<List<AquaDevice>>.value(const <AquaDevice>[]);
  }

  final repository = ref.watch(deviceRepositoryProvider);
  final controller = StreamController<List<AquaDevice>>();
  List<AquaDevice>? latestDevices;
  var evaluationTick = 0;

  void emitCurrent() {
    final snapshot = latestDevices;
    if (snapshot == null || controller.isClosed) return;
    controller.add(
      snapshot
          .map((device) => device.withEvaluationTick(evaluationTick))
          .toList(growable: false),
    );
  }

  final subscription = repository.watchUserDevices(ownerId: userId).listen(
    (devices) {
      latestDevices = devices;
      emitCurrent();
    },
    onError: (Object error, StackTrace stackTrace) {
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    },
  );

  final periodicTimer = Timer.periodic(const Duration(seconds: 10), (_) {
    evaluationTick++;
    emitCurrent();
  });

  ref.onDispose(() {
    periodicTimer.cancel();
    subscription.cancel();
    controller.close();
  });

  return controller.stream;
});

/// Notifier untuk mengelola dan menyimpan `selected_device_id` terakhir
/// di `SharedPreferences`.
class SelectedDeviceIdNotifier extends Notifier<String?> {
  @override
  String? build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final saved = prefs?.getString(SupabaseConfig.selectedDevicePrefsKey);
    if (saved == null || saved.trim().isEmpty) {
      return null;
    }
    return saved.trim();
  }

  /// Memilih kolam/perangkat aktif dan menyimpannya ke `SharedPreferences`.
  Future<void> selectDevice(String? deviceId) async {
    final normalized =
        (deviceId == null || deviceId.trim().isEmpty) ? null : deviceId.trim();
    state = normalized;

    final prefs =
        ref.read(sharedPreferencesProvider) ??
        await SharedPreferences.getInstance();
    if (normalized == null) {
      await prefs.remove(SupabaseConfig.selectedDevicePrefsKey);
    } else {
      await prefs.setString(SupabaseConfig.selectedDevicePrefsKey, normalized);
    }
  }
}

/// Provider ID perangkat yang dipilih pengguna.
final selectedDeviceIdProvider =
    NotifierProvider<SelectedDeviceIdNotifier, String?>(
      SelectedDeviceIdNotifier.new,
    );

/// Perangkat (`AquaDevice`) yang sedang aktif saat ini.
/// Otomatis memilih perangkat pertama apabila `selectedDeviceId` belum ada
/// atau sudah dilepas tautannya, serta ter-evaluasi ulang setiap 10 detik.
final activeDeviceProvider = Provider<AquaDevice?>((ref) {
  final devicesAsync = ref.watch(userDevicesProvider);
  final selectedId = ref.watch(selectedDeviceIdProvider);

  final devices = devicesAsync.asData?.value;
  if (devices == null || devices.isEmpty) {
    return null;
  }

  if (selectedId != null && selectedId.isNotEmpty) {
    for (final device in devices) {
      if (device.id == selectedId) {
        return device;
      }
    }
  }

  return devices.first;
});

/// Versi `AsyncValue<AquaDevice?>` untuk membedakan status pemuatan awal
/// dari kondisi pengguna belum memiliki perangkat (`EmptyDeviceState`).
final activeDeviceAsyncProvider = Provider<AsyncValue<AquaDevice?>>((ref) {
  final devicesAsync = ref.watch(userDevicesProvider);
  final selectedId = ref.watch(selectedDeviceIdProvider);

  return devicesAsync.whenData((devices) {
    if (devices.isEmpty) return null;
    if (selectedId != null && selectedId.isNotEmpty) {
      for (final device in devices) {
        if (device.id == selectedId) {
          return device;
        }
      }
    }
    return devices.first;
  });
});

// =============================================================================
// DEVICE-SCOPED FAMILY STREAM PROVIDERS (STRICTLY FILTERED BY deviceId)
// =============================================================================

/// Stream real-time telemetri perangkat keras (`hardware_telemetry`) per `deviceId`.
final hardwareTelemetryProvider = StreamProvider.autoDispose
    .family<HardwareTelemetry?, String>((ref, deviceId) {
      if (deviceId.trim().isEmpty || !SupabaseConfig.isInitialized) {
        return Stream<HardwareTelemetry?>.value(null);
      }
      return ref.watch(deviceRepositoryProvider).watchHardwareTelemetry(deviceId);
    });

/// Stream real-time daftar jadwal pakan (`feeding_schedules`) per `deviceId`.
final feedingSchedulesProvider = StreamProvider.autoDispose
    .family<List<FeedingSchedule>, String>((ref, deviceId) {
      if (deviceId.trim().isEmpty || !SupabaseConfig.isInitialized) {
        return Stream<List<FeedingSchedule>>.value(const <FeedingSchedule>[]);
      }
      return ref.watch(deviceRepositoryProvider).watchFeedingSchedules(deviceId);
    });

/// Stream real-time riwayat pemberian pakan (`feeding_logs`) per `deviceId`.
final feedingLogsProvider = StreamProvider.autoDispose
    .family<List<FeedingLog>, String>((ref, deviceId) {
      if (deviceId.trim().isEmpty || !SupabaseConfig.isInitialized) {
        return Stream<List<FeedingLog>>.value(const <FeedingLog>[]);
      }
      return ref.watch(deviceRepositoryProvider).watchFeedingLogs(deviceId);
    });

/// Stream real-time log terminal kesehatan sistem (`terminal_logs`) per `deviceId`.
final terminalLogsProvider = StreamProvider.autoDispose
    .family<List<TerminalLog>, String>((ref, deviceId) {
      if (deviceId.trim().isEmpty || !SupabaseConfig.isInitialized) {
        return Stream<List<TerminalLog>>.value(const <TerminalLog>[]);
      }
      return ref.watch(deviceRepositoryProvider).watchTerminalLogs(deviceId);
    });

/// Stream real-time daftar perintah remote (`device_commands`) per `deviceId`.
final deviceCommandsProvider = StreamProvider.autoDispose
    .family<List<DeviceCommand>, String>((ref, deviceId) {
      if (deviceId.trim().isEmpty || !SupabaseConfig.isInitialized) {
        return Stream<List<DeviceCommand>>.value(const <DeviceCommand>[]);
      }
      return ref.watch(deviceRepositoryProvider).watchDeviceCommands(deviceId);
    });

/// Perintah remote paling mutakhir untuk `deviceId` (berguna untuk pelacak status eksekusi).
final latestDeviceCommandProvider = Provider.autoDispose
    .family<DeviceCommand?, String>((ref, deviceId) {
      final commands = ref.watch(deviceCommandsProvider(deviceId)).asData?.value;
      if (commands == null || commands.isEmpty) {
        return null;
      }
      return commands.first;
    });
