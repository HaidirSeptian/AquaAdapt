import 'package:aquaadapt/models/aqua_device.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AquaDevice computed production properties', () {
    final baseTime = DateTime.utc(2026, 11, 29, 3, 0, 0);

    test('isOnline evaluates strictly within 60 seconds heartbeat window', () {
      final onlineDevice = AquaDevice(
        id: 'dev-1',
        serialNumber: 'AQA-2026-0001',
        lastHeartbeatAt: DateTime.now().subtract(const Duration(seconds: 30)),
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(onlineDevice.isOnline, isTrue);

      final offlineDevice = AquaDevice(
        id: 'dev-1',
        serialNumber: 'AQA-2026-0001',
        lastHeartbeatAt: DateTime.now().subtract(const Duration(seconds: 90)),
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(offlineDevice.isOnline, isFalse);

      final neverConnectedDevice = AquaDevice(
        id: 'dev-1',
        serialNumber: 'AQA-2026-0001',
        lastHeartbeatAt: null,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(neverConnectedDevice.isOnline, isFalse);
    });

    test('estimatedGramsPerDispense and hopperPercentage compute accurately', () {
      final device = AquaDevice(
        id: 'dev-1',
        serialNumber: 'AQA-2026-0001',
        dispenseDurationSec: 2,
        calibrationGramsPerSec: 37.5,
        hopperCapacityGrams: 10000,
        hopperRemainingGrams: 7450,
        createdAt: baseTime,
        updatedAt: baseTime,
      );

      expect(device.estimatedGramsPerDispense, closeTo(75.0, 0.001));
      expect(device.hopperPercentage, closeTo(0.745, 0.0001));
    });
  });
}
