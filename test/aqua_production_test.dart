import 'package:aquaadapt/core/theme/app_theme.dart';
import 'package:aquaadapt/core/utils/aqua_formatters.dart';
import 'package:aquaadapt/core/utils/pairing_qr_parser.dart';
import 'package:aquaadapt/features/shell/main_shell.dart';
import 'package:aquaadapt/models/aqua_device.dart';
import 'package:aquaadapt/models/feeding_log.dart';
import 'package:aquaadapt/models/feeding_schedule.dart';
import 'package:aquaadapt/providers/aqua_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final baseTime = DateTime.utc(2026, 11, 29, 3, 0, 0);

  group('AquaDevice.isOnline (Window 60 Detik)', () {
    test('mengembalikan true jika heartbeat 30 detik lalu', () {
      final device = AquaDevice(
        id: 'dev-online',
        serialNumber: 'AQA-2026-0001',
        lastHeartbeatAt: DateTime.now().subtract(const Duration(seconds: 30)),
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(device.isOnline, isTrue);
    });

    test('mengembalikan false jika heartbeat 90 detik lalu', () {
      final device = AquaDevice(
        id: 'dev-offline',
        serialNumber: 'AQA-2026-0001',
        lastHeartbeatAt: DateTime.now().subtract(const Duration(seconds: 90)),
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(device.isOnline, isFalse);
    });

    test('mengembalikan false jika lastHeartbeatAt bernilai null', () {
      final device = AquaDevice(
        id: 'dev-null',
        serialNumber: 'AQA-2026-0001',
        lastHeartbeatAt: null,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(device.isOnline, isFalse);
    });
  });

  group('Kalkulasi Pakan, Hopper & Estimasi Biaya Rupiah', () {
    test('estimatedGramsPerDispense menghitung durasi x kalibrasi gram/detik', () {
      final standardDevice = AquaDevice(
        id: 'dev-1',
        serialNumber: 'AQA-2026-0001',
        dispenseDurationSec: 2,
        calibrationGramsPerSec: 37.5,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(standardDevice.estimatedGramsPerDispense, closeTo(75.0, 0.001));

      final customDevice = AquaDevice(
        id: 'dev-2',
        serialNumber: 'AQA-2026-0002',
        dispenseDurationSec: 3,
        calibrationGramsPerSec: 42.0,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(customDevice.estimatedGramsPerDispense, closeTo(126.0, 0.001));
    });

    test('hopperPercentage berada dalam rentang 0.0 - 1.0 dan aman saat kapasitas 0', () {
      final normalHopper = AquaDevice(
        id: 'dev-1',
        serialNumber: 'AQA-2026-0001',
        hopperCapacityGrams: 10000,
        hopperRemainingGrams: 7450,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(normalHopper.hopperPercentage, closeTo(0.745, 0.0001));

      final overfillHopper = normalHopper.copyWith(hopperRemainingGrams: 12000);
      expect(overfillHopper.hopperPercentage, 1.0);

      final emptyCapacity = normalHopper.copyWith(hopperCapacityGrams: 0);
      expect(emptyCapacity.hopperPercentage, 0.0);
    });

    test('estimasi biaya pakan (Rupiah) dihitung akurat dan diformat id_ID', () {
      final log = FeedingLog(
        id: 1,
        deviceId: 'dev-1',
        recordedAt: baseTime,
        triggerSource: 'SCHEDULE',
        aiDecision: 'FULL',
        motorStatus: 'OFF',
        feedGrams: 4350,
        cycleLoops: 2,
        aiAccuracy: 0.91,
      );

      final costRupiah = log.estimatedCostRupiah(14000);
      expect(costRupiah, closeTo(60900.0, 0.001));
      expect(AquaFormatters.formatRupiah(costRupiah), 'Rp 60.900');
    });
  });

  group('PairingQrParser (Format Pipe & JSON)', () {
    test('mem-parsing format pipe AQA-2026-0001|123456', () {
      final parsed = PairingQrParser.parse('AQA-2026-0001|123456');
      expect(parsed, isNotNull);
      expect(parsed!.serialNumber, 'AQA-2026-0001');
      expect(parsed.pin, '123456');

      final padded = PairingQrParser.parse('  aqa-2026-0002 | 654321  ');
      expect(padded, isNotNull);
      expect(padded!.serialNumber, 'AQA-2026-0002');
      expect(padded.pin, '654321');
    });

    test('mem-parsing format JSON standar maupun key ringkas', () {
      final parsedJson = PairingQrParser.parse(
        '{"serial":"AQA-2026-0001","pin":"123456"}',
      );
      expect(parsedJson, isNotNull);
      expect(parsedJson!.serialNumber, 'AQA-2026-0001');
      expect(parsedJson.pin, '123456');

      final parsedShort = PairingQrParser.parse(
        '{"sn":"aqa-2026-0003","p":"998877"}',
      );
      expect(parsedShort, isNotNull);
      expect(parsedShort!.serialNumber, 'AQA-2026-0003');
      expect(parsedShort.pin, '998877');
    });

    test('mengembalikan null untuk payload QR tidak valid', () {
      expect(PairingQrParser.parse(''), isNull);
      expect(PairingQrParser.parse('AQA-2026-0001'), isNull);
      expect(PairingQrParser.parse('AQA-2026-0001|'), isNull);
      expect(PairingQrParser.parse('{"serial":"AQA-2026-0001"}'), isNull);
      expect(PairingQrParser.parse('{invalid-json'), isNull);
    });
  });

  group('UI/UX Responsivitas 360dp & Material Icons Verification', () {
    testWidgets(
      'MainShell + OverviewScreen bebas overflow di 360dp dan memakai MaterialIcons',
      (tester) async {
        await initializeDateFormatting('id_ID');
        GoogleFonts.config.allowRuntimeFetching = false;
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();

        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final device = AquaDevice(
          id: 'dev-ui-test',
          serialNumber: 'AQA-2026-0001',
          pondName: 'Kolam Lele Polinela',
          fishType: 'Lele',
          lastHeartbeatAt: null,
          createdAt: baseTime,
          updatedAt: baseTime,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              userDevicesProvider.overrideWithValue(
                AsyncValue.data(<AquaDevice>[device]),
              ),
              activeDeviceAsyncProvider.overrideWithValue(
                AsyncValue.data(device),
              ),
              feedingSchedulesProvider(device.id).overrideWithValue(
                AsyncValue.data(<FeedingSchedule>[
                  FeedingSchedule(
                    id: 1,
                    deviceId: device.id,
                    protocolCode: '#A-1700',
                    scheduleTime: '17:00',
                    scheduleType: 'Berbasis AI',
                    durationSec: 2,
                    isActive: true,
                    createdAt: baseTime,
                  ),
                ]),
              ),
              feedingLogsProvider(device.id).overrideWithValue(
                const AsyncValue.data(<FeedingLog>[]),
              ),
              hardwareTelemetryProvider(device.id).overrideWithValue(
                const AsyncValue.data(null),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const MainShell(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Pastikan tidak ada grammar error double-terhubung / double-WIB
        expect(find.textContaining('Belum pernah terhubung WIB'), findsNothing);
        expect(
          find.textContaining('Perangkat belum pernah terhubung'),
          findsOneWidget,
        );

        // Pastikan seluruh ikon yang dirender memakai MaterialIcons (bukan Lucide yang hilang)
        final icons = tester.widgetList<Icon>(find.byType(Icon));
        expect(icons, isNotEmpty);
        for (final iconWidget in icons) {
          expect(iconWidget.icon?.fontFamily, 'MaterialIcons');
        }
      },
    );
  });
}
