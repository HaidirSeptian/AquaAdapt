import 'dart:convert';

/// Hasil parsing payload QR Code untuk penautan perangkat AquaAdapt.
class PairingQrData {
  final String serialNumber;
  final String pin;

  const PairingQrData({
    required this.serialNumber,
    required this.pin,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PairingQrData &&
          other.serialNumber == serialNumber &&
          other.pin == pin;

  @override
  int get hashCode => Object.hash(serialNumber, pin);
}

/// Parser payload QR Code resmi AquaAdapt.
/// Mendukung:
/// - Format pipe: `AQA-2026-0001|123456`
/// - Format JSON: `{"serial":"AQA-2026-0001","pin":"123456"}` (atau `sn`/`p`)
class PairingQrParser {
  const PairingQrParser._();

  static PairingQrData? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          final serial = (decoded['serial'] ?? decoded['sn'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
          final pin = (decoded['pin'] ?? decoded['p'] ?? '').toString().trim();
          if (serial.isNotEmpty && pin.isNotEmpty) {
            return PairingQrData(serialNumber: serial, pin: pin);
          }
        }
      } catch (_) {
        return null;
      }
      return null;
    }

    if (trimmed.contains('|')) {
      final parts = trimmed.split('|');
      if (parts.length >= 2) {
        final serial = parts[0].trim().toUpperCase();
        final pin = parts[1].trim();
        if (serial.isNotEmpty && pin.isNotEmpty) {
          return PairingQrData(serialNumber: serial, pin: pin);
        }
      }
    }

    return null;
  }
}
