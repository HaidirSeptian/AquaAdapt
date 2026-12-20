import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/pairing_qr_parser.dart';
import '../../core/utils/supabase_error_mapper.dart';
import '../../providers/aqua_providers.dart';

/// Daftar jenis ikan yang didukung aplikasi AquaAdapt.
const List<String> kFishTypes = ['Lele', 'Nila', 'Gurame', 'Patin', 'Lainnya'];

/// Halaman penautan perangkat AquaAdapt baru:
/// - Scan QR (format `AQA-2026-0001|123456` atau JSON `{"serial":"...","pin":"..."}`)
/// - Input manual serial, PIN, nama kolam, jenis ikan
/// - Panggil RPC `claim_device` → pilih perangkat sebagai aktif → kembali ke dashboard
class PairDeviceScreen extends ConsumerStatefulWidget {
  const PairDeviceScreen({super.key});

  @override
  ConsumerState<PairDeviceScreen> createState() => _PairDeviceScreenState();
}

class _PairDeviceScreenState extends ConsumerState<PairDeviceScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _serialController = TextEditingController();
  final _pinController = TextEditingController();
  final _pondNameController = TextEditingController();

  String _selectedFishType = kFishTypes.first;
  bool _isLoading = false;
  bool _isScannerOpen = false;
  String? _errorMessage;
  String? _qrScanned;

  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  @override
  void dispose() {
    _serialController.dispose();
    _pinController.dispose();
    _pondNameController.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  /// Parse QR yang mendukung:
  /// - Format pipe: `AQA-2026-0001|123456`
  /// - Format JSON: `{"serial":"AQA-2026-0001","pin":"123456"}`
  bool _parseQrPayload(String raw) {
    final parsed = PairingQrParser.parse(raw);
    if (parsed == null) return false;
    _serialController.text = parsed.serialNumber;
    _pinController.text = parsed.pin;
    return true;
  }

  void _onQrDetected(BarcodeCapture capture) {
    final barcode = capture.barcodes.firstOrNull;
    final raw = barcode?.rawValue;
    if (raw == null || raw.isEmpty) return;

    final success = _parseQrPayload(raw);
    if (success && mounted) {
      setState(() {
        _isScannerOpen = false;
        _qrScanned = raw;
        _errorMessage = null;
      });
      _scannerController.stop();
    }
  }

  Future<void> _claimDevice() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final deviceId = await ref
          .read(deviceRepositoryProvider)
          .claimDevice(
            serialNumber: _serialController.text.trim().toUpperCase(),
            pin: _pinController.text.trim(),
            pondName: _pondNameController.text.trim(),
            fishType: _selectedFishType,
          );

      // Pilih perangkat baru sebagai kolam aktif
      await ref.read(selectedDeviceIdProvider.notifier).selectDevice(deviceId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perangkat berhasil ditautkan!'),
            backgroundColor: AppTheme.success,
          ),
        );
        // Kembali hingga ke root (MainShell)
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = SupabaseErrorMapper.toUserMessage(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Hubungkan Perangkat AquaAdapt'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Info Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Scan QR Code pada bodi alat AquaAdapt, atau masukkan Nomor Seri dan PIN Pairing yang tertera di kardus kemasan.',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.primary,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Tombol Scan QR
                _isScannerOpen ? _buildQrScanner() : _buildScanButton(),

                const SizedBox(height: 20),

                // Divider "atau"
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'atau masukkan manual',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 20),

                // QR Scanned Badge
                if (_qrScanned != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.success.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppTheme.success.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 17,
                          color: AppTheme.success,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'QR berhasil dipindai. Data telah terisi otomatis.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.success,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Error Banner
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.danger.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.error_outline_rounded,
                            size: 16,
                            color: AppTheme.danger,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Form Manual
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _serialController,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Nomor Seri Alat',
                          hintText: 'AQA-2026-0001',
                          prefixIcon: Icon(
                            Icons.developer_board_rounded,
                            size: 18,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        onChanged: (v) {
                          final upper = v.toUpperCase();
                          if (v != upper) {
                            _serialController.value = _serialController.value
                                .copyWith(
                                  text: upper,
                                  selection: TextSelection.collapsed(
                                    offset: upper.length,
                                  ),
                                );
                          }
                        },
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.isEmpty) {
                            return 'Nomor seri wajib diisi.';
                          }
                          if (val.length < 5) {
                            return 'Nomor seri tidak valid.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _pinController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: 'PIN Pairing (6 Digit)',
                          hintText: '123456',
                          counterText: '',
                          prefixIcon: Icon(
                            Icons.pin_outlined,
                            size: 18,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.isEmpty) return 'PIN wajib diisi.';
                          if (val.length != 6) return 'PIN harus 6 digit.';
                          if (!RegExp(r'^\d{6}$').hasMatch(val)) {
                            return 'PIN hanya berisi angka.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _pondNameController,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Nama Kolam',
                          hintText: 'Kolam Lele A1',
                          prefixIcon: Icon(
                            Icons.waves_rounded,
                            size: 18,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        validator: (v) {
                          if ((v?.trim() ?? '').isEmpty) {
                            return 'Nama kolam wajib diisi.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),

                      // Fish Type Chips
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Jenis Ikan',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: kFishTypes
                                .map(
                                  (fish) => ChoiceChip(
                                    label: Text(fish),
                                    selected: _selectedFishType == fish,
                                    onSelected: (_) => setState(
                                      () => _selectedFishType = fish,
                                    ),
                                    selectedColor: AppTheme.primary,
                                    labelStyle: TextStyle(
                                      fontSize: 13,
                                      color: _selectedFishType == fish
                                          ? Colors.white
                                          : AppTheme.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      side: BorderSide(
                                        color: _selectedFishType == fish
                                            ? AppTheme.primary
                                            : AppTheme.border,
                                      ),
                                    ),
                                    backgroundColor: AppTheme.surface,
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // Tombol Hubungkan
                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _claimDevice,
                    icon: _isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.link_rounded, size: 19),
                    label: Text(
                      _isLoading
                          ? 'Menghubungkan...'
                          : 'Hubungkan ke Akun Saya',
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScanButton() {
    return GestureDetector(
      onTap: () {
        setState(() {
          _isScannerOpen = true;
          _qrScanned = null;
        });
        _scannerController.start();
      },
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppTheme.primary.withValues(alpha: 0.4),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.qr_code_scanner_rounded,
              size: 24,
              color: AppTheme.primary,
            ),
            const SizedBox(width: 12),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Scan QR Code Alat',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                ),
                Text(
                  'Arahkan kamera ke QR di bodi unit AquaAdapt',
                  style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQrScanner() {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 260,
            child: Stack(
              children: [
                MobileScanner(
                  controller: _scannerController,
                  onDetect: _onQrDetected,
                ),
                // Overlay sudut
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: AppTheme.primary,
                            width: 2.5,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Arahkan ke QR Code di bodi alat',
              style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
            ),
            TextButton.icon(
              onPressed: () {
                _scannerController.stop();
                setState(() => _isScannerOpen = false);
              },
              icon: const Icon(Icons.close_rounded, size: 16),
              label: const Text('Tutup'),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.textSecondary,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
