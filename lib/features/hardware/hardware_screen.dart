import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/aqua_formatters.dart';
import '../../core/widgets/aqua_ui.dart';
import '../../models/aqua_device.dart';
import '../../models/hardware_telemetry.dart';
import '../../models/terminal_log.dart';
import '../../providers/aqua_providers.dart';
import '../../repositories/device_repository.dart';

// =============================================================================
// HARDWARE SCREEN — Diagnostik & Pengaturan Perangkat Keras
// =============================================================================

class HardwareScreen extends ConsumerStatefulWidget {
  const HardwareScreen({super.key, required this.device});
  final AquaDevice device;

  @override
  ConsumerState<HardwareScreen> createState() => _HardwareScreenState();
}

class _HardwareScreenState extends ConsumerState<HardwareScreen> {
  // ── Form Edit Unit ────────────────────────────────────────────────────────
  final _settingsFormKey = GlobalKey<FormState>();
  late TextEditingController _pondCtrl;
  late TextEditingController _fishCtrl;
  late TextEditingController _streamCtrl;
  bool _isSettingSaving = false;
  bool _isCalibrateLoading = false;
  bool _isClearingLogs = false;

  @override
  void initState() {
    super.initState();
    _pondCtrl = TextEditingController(text: widget.device.pondName);
    _fishCtrl = TextEditingController(text: widget.device.fishType);
    _streamCtrl = TextEditingController(text: widget.device.streamUrl);
  }

  @override
  void didUpdateWidget(covariant HardwareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device.id != widget.device.id) {
      _pondCtrl.text = widget.device.pondName;
      _fishCtrl.text = widget.device.fishType;
      _streamCtrl.text = widget.device.streamUrl;
    } else {
      if (oldWidget.device.pondName != widget.device.pondName) {
        _pondCtrl.text = widget.device.pondName;
      }
      if (oldWidget.device.fishType != widget.device.fishType) {
        _fishCtrl.text = widget.device.fishType;
      }
      if (oldWidget.device.streamUrl != widget.device.streamUrl) {
        _streamCtrl.text = widget.device.streamUrl;
      }
    }
  }

  @override
  void dispose() {
    _pondCtrl.dispose();
    _fishCtrl.dispose();
    _streamCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final telemetryAsync =
        ref.watch(hardwareTelemetryProvider(widget.device.id));
    final logsAsync = ref.watch(terminalLogsProvider(widget.device.id));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(hardwareTelemetryProvider(widget.device.id));
        ref.invalidate(terminalLogsProvider(widget.device.id));
      },
      color: AppTheme.primary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          // ── 1. Kartu Jetson Nano ──────────────────────────────────────────
          const _SectionHeader(
            icon: Icons.developer_board_rounded,
            title: 'JETSON NANO',
          ),
          const SizedBox(height: 10),
          telemetryAsync.when(
            loading: () => const _TelemetryPlaceholder(),
            error: (err, _) => _ErrorCard(message: 'Telemetri: $err'),
            data: (telem) => telem == null
                ? const _EmptyTelemetry()
                : _JetsonCard(telemetry: telem),
          ),
          const SizedBox(height: 20),

          // ── 2. Kartu Kamera / Visi ────────────────────────────────────────
          const _SectionHeader(
            icon: Icons.videocam_rounded,
            title: 'SISTEM KAMERA / VISI',
          ),
          const SizedBox(height: 10),
          telemetryAsync.when(
            loading: () => const _TelemetryPlaceholder(),
            error: (_, _) => const SizedBox.shrink(),
            data: (telem) => _CameraCard(telemetry: telem),
          ),
          const SizedBox(height: 20),

          // ── 3. Kartu Motor ────────────────────────────────────────────────
          const _SectionHeader(
            icon: Icons.electric_bolt_rounded,
            title: 'MOTOR PENGGERAK UTAMA',
          ),
          const SizedBox(height: 10),
          telemetryAsync.when(
            loading: () => const _TelemetryPlaceholder(),
            error: (_, _) => const SizedBox.shrink(),
            data: (telem) => _MotorCard(telemetry: telem),
          ),
          const SizedBox(height: 20),

          // ── 4. Terminal ───────────────────────────────────────────────────
          const _SectionHeader(
            icon: Icons.terminal_rounded,
            title: 'KESEHATAN SISTEM // TERMINAL',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SmallActionBtn(
                label: 'Kalibrasi Motor',
                icon: Icons.tune_rounded,
                loading: _isCalibrateLoading,
                disabled: !widget.device.isOnline,
                onTap: _calibrateMotor,
              ),
              _SmallActionBtn(
                label: 'Bersihkan Log',
                icon: Icons.delete_sweep_rounded,
                loading: _isClearingLogs,
                color: AppTheme.danger,
                onTap: _clearLogs,
              ),
            ],
          ),
          const SizedBox(height: 10),
          logsAsync.when(
            loading: () => const _TelemetryPlaceholder(),
            error: (err, _) => _ErrorCard(message: 'Log: $err'),
            data: (logs) => _TerminalPanel(logs: logs),
          ),
          const SizedBox(height: 20),

          // ── 5. Informasi & Pengaturan Unit ────────────────────────────────
          const _SectionHeader(
            icon: Icons.info_outline_rounded,
            title: 'INFORMASI & PENGATURAN UNIT',
          ),
          const SizedBox(height: 10),
          _DeviceInfoCard(device: widget.device),
          const SizedBox(height: 14),
          _DeviceSettingsForm(
            formKey: _settingsFormKey,
            device: widget.device,
            pondCtrl: _pondCtrl,
            fishCtrl: _fishCtrl,
            streamCtrl: _streamCtrl,
            isSaving: _isSettingSaving,
            onSave: _saveSettings,
          ),
          const SizedBox(height: 14),
          _UnpairButton(device: widget.device),
        ],
      ),
    );
  }

  // ── Aksi Kalibrasi Motor ──────────────────────────────────────────────────
  Future<void> _calibrateMotor() async {
    if (_isCalibrateLoading || !widget.device.isOnline) return;
    setState(() => _isCalibrateLoading = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .sendCommand(widget.device.id, AquaCommands.calibrateMotor);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Perintah Kalibrasi Motor dikirim ke Jetson Nano.'),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim kalibrasi: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isCalibrateLoading = false);
    }
  }

  // ── Aksi Bersihkan Log ────────────────────────────────────────────────────
  Future<void> _clearLogs() async {
    if (_isClearingLogs) return;
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bersihkan Log Terminal?'),
        content: const Text(
          'Seluruh entri log terminal kesehatan perangkat ini akan dihapus permanen. '
          'Lanjutkan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isClearingLogs = true);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .clearTerminalLogs(widget.device.id);
      ref.invalidate(terminalLogsProvider(widget.device.id));
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Log terminal berhasil dihapus.'),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal menghapus log: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isClearingLogs = false);
    }
  }

  // ── Simpan Pengaturan Unit ────────────────────────────────────────────────
  Future<void> _saveSettings() async {
    if (_isSettingSaving) return;
    if (!(_settingsFormKey.currentState?.validate() ?? false)) return;
    setState(() => _isSettingSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(deviceRepositoryProvider).updateDeviceConfig(
            widget.device.id,
            pondName: _pondCtrl.text.trim(),
            fishType: _fishCtrl.text.trim(),
            streamUrl: _streamCtrl.text.trim(),
          );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Pengaturan unit berhasil disimpan.'),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan pengaturan: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSettingSaving = false);
    }
  }
}

// =============================================================================
// KARTU JETSON NANO (CPU, GPU, RAM)
// =============================================================================

class _JetsonCard extends StatelessWidget {
  const _JetsonCard({required this.telemetry});
  final HardwareTelemetry telemetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _TempGauge(
                  label: 'CPU',
                  value: telemetry.cpuTemp,
                  icon: Icons.thermostat_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TempGauge(
                  label: 'GPU',
                  value: telemetry.gpuTemp,
                  icon: Icons.memory_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _RamBar(telemetry: telemetry),
        ],
      ),
    );
  }
}

class _TempGauge extends StatelessWidget {
  const _TempGauge({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final double value;
  final IconData icon;

  Color get _color {
    if (value >= 80) return AppTheme.danger;
    if (value >= 65) return AppTheme.warning;
    return AppTheme.success;
  }

  String get _status {
    if (value >= 80) return 'PANAS';
    if (value >= 65) return 'HANGAT';
    return 'NORMAL';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: _color),
          const SizedBox(height: 6),
          Text(
            '${value.toStringAsFixed(1)}°C',
            style: AppTheme.mono(fontSize: 18, color: _color),
          ),
          const SizedBox(height: 2),
          Text(
            '$label — $_status',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: _color,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _RamBar extends StatelessWidget {
  const _RamBar({required this.telemetry});
  final HardwareTelemetry telemetry;

  @override
  Widget build(BuildContext context) {
    final pct = telemetry.ramUsagePercentage;
    final color = pct >= 0.90
        ? AppTheme.danger
        : pct >= 0.75
            ? AppTheme.warning
            : AppTheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Memori (RAM)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            Text(
              '${telemetry.ramUsedGb.toStringAsFixed(2)} / '
              '${telemetry.ramTotalGb.toStringAsFixed(1)} GB — '
              '${(pct * 100).toStringAsFixed(0)}%',
              style: AppTheme.mono(fontSize: 11, color: color),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 8,
            backgroundColor: AppTheme.border,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// KARTU KAMERA / VISI
// =============================================================================

class _CameraCard extends StatelessWidget {
  const _CameraCard({required this.telemetry});
  final HardwareTelemetry? telemetry;

  @override
  Widget build(BuildContext context) {
    final t = telemetry;
    final isOnline = t != null && t.cameraStatus == 'ONLINE';
    final statusColor = isOnline ? AppTheme.success : AppTheme.textMuted;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          // FPS
          Expanded(
            child: _MetricTile(
              label: 'FPS',
              value: t != null ? t.cameraFps.toStringAsFixed(1) : '-',
              icon: Icons.speed_rounded,
            ),
          ),
          const SizedBox(width: 8),
          // Resolusi
          Expanded(
            child: _MetricTile(
              label: 'Resolusi',
              value: t?.cameraResolution ?? '-',
              icon: Icons.aspect_ratio_rounded,
            ),
          ),
          const SizedBox(width: 8),
          // Status
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isOnline ? 'ONLINE' : 'OFFLINE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// KARTU MOTOR
// =============================================================================

class _MotorCard extends StatelessWidget {
  const _MotorCard({required this.telemetry});
  final HardwareTelemetry? telemetry;

  @override
  Widget build(BuildContext context) {
    final t = telemetry;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: _MetricTile(
              label: 'Tegangan',
              value: t != null ? '${t.motorVoltage.toStringAsFixed(1)} V' : '-',
              icon: Icons.electric_bolt_rounded,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _MetricTile(
              label: 'RPM',
              value: t != null ? '${t.motorRpm}' : '-',
              icon: Icons.speed_rounded,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _MetricTile(
              label: 'Beban',
              value: t != null ? '${t.motorLoadPct}%' : '-',
              icon: Icons.settings_input_component_rounded,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// PANEL TERMINAL LOG
// =============================================================================

class _TerminalPanel extends StatelessWidget {
  const _TerminalPanel({required this.logs});
  final List<TerminalLog> logs;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 300),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header bar ──────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: logs.isEmpty ? AppTheme.textMuted : AppTheme.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'root@aqua-mon:~#',
                  style: AppTheme.mono(
                    fontSize: 11,
                    color: const Color(0xFF94A3B8),
                  ),
                ),
                const Spacer(),
                Text(
                  '${logs.length} entri',
                  style: AppTheme.mono(
                    fontSize: 10,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          // ── Log entries ─────────────────────────────────────────────────
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  '~ Belum ada log terminal ~',
                  style: AppTheme.mono(
                    fontSize: 12,
                    color: const Color(0xFF475569),
                  ),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                itemCount: logs.length,
                itemBuilder: (_, i) => _TerminalLine(log: logs[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _TerminalLine extends StatelessWidget {
  const _TerminalLine({required this.log});
  final TerminalLog log;

  Color get _levelColor {
    return switch (log.level) {
      'DARURAT' => AppTheme.danger,
      'PERINGATAN' => AppTheme.warning,
      _ => AppTheme.success,
    };
  }

  @override
  Widget build(BuildContext context) {
    final wib = AquaFormatters.toWib(log.createdAt);
    final ts =
        '${wib.hour.toString().padLeft(2, '0')}:'
        '${wib.minute.toString().padLeft(2, '0')}:'
        '${wib.second.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: RichText(
        text: TextSpan(
          style: AppTheme.mono(fontSize: 11, color: const Color(0xFF94A3B8)),
          children: [
            TextSpan(
              text: '$ts ',
              style: AppTheme.mono(
                fontSize: 10,
                color: const Color(0xFF64748B),
              ),
            ),
            TextSpan(
              text: '[${log.level}] ',
              style: AppTheme.mono(fontSize: 11, color: _levelColor),
            ),
            TextSpan(text: log.message),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// KARTU INFORMASI PERANGKAT (READ-ONLY)
// =============================================================================

class _DeviceInfoCard extends StatelessWidget {
  const _DeviceInfoCard({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _InfoRow(label: 'Nomor Seri', value: device.serialNumber),
          _InfoRow(label: 'Nama Kolam', value: device.pondName),
          _InfoRow(label: 'Jenis Ikan', value: device.fishType),
          _InfoRow(label: 'Firmware', value: device.firmwareVersion),
          _InfoRow(
            label: 'Last Heartbeat',
            value: AquaFormatters.formatRelativeWib(device.lastHeartbeatAt),
          ),
          _InfoRow(
            label: 'Dipasangkan',
            value: device.pairedAt != null
                ? AquaFormatters.formatDateTimeWib(device.pairedAt!)
                : '-',
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });
  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTheme.mono(
                fontSize: 12,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// FORM PENGATURAN PERANGKAT
// =============================================================================

class _DeviceSettingsForm extends StatelessWidget {
  const _DeviceSettingsForm({
    required this.formKey,
    required this.device,
    required this.pondCtrl,
    required this.fishCtrl,
    required this.streamCtrl,
    required this.isSaving,
    required this.onSave,
  });

  final GlobalKey<FormState> formKey;
  final AquaDevice device;
  final TextEditingController pondCtrl;
  final TextEditingController fishCtrl;
  final TextEditingController streamCtrl;
  final bool isSaving;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit Pengaturan Unit',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: pondCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Kolam',
                prefixIcon: Icon(Icons.waves_rounded, size: 18),
              ),
              validator: (v) {
                if (v == null || v.trim().length < 2) {
                  return 'Nama kolam minimal 2 karakter';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: fishCtrl,
              decoration: const InputDecoration(
                labelText: 'Jenis Ikan',
                prefixIcon: Icon(Icons.set_meal_rounded, size: 18),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Jenis ikan tidak boleh kosong';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: streamCtrl,
              decoration: const InputDecoration(
                labelText: 'Stream URL Kamera (opsional)',
                hintText: 'rtsp://... atau http://...:8080/stream',
                prefixIcon: Icon(Icons.link_rounded, size: 18),
              ),
              keyboardType: TextInputType.url,
              validator: (v) {
                final val = v?.trim() ?? '';
                if (val.isEmpty) return null;
                final uri = Uri.tryParse(val);
                if (uri == null ||
                    !uri.hasScheme ||
                    !(val.startsWith('http://') ||
                        val.startsWith('https://') ||
                        val.startsWith('rtsp://'))) {
                  return 'Gunakan URL diawali http://, https://, atau rtsp://';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isSaving ? null : onSave,
                icon: isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: Text(isSaving ? 'Menyimpan...' : 'Simpan Pengaturan'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// TOMBOL LEPAS TAUTAN PERANGKAT (BAHAYA)
// =============================================================================

class _UnpairButton extends ConsumerStatefulWidget {
  const _UnpairButton({required this.device});
  final AquaDevice device;

  @override
  ConsumerState<_UnpairButton> createState() => _UnpairButtonState();
}

class _UnpairButtonState extends ConsumerState<_UnpairButton> {
  bool _isUnpairing = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.danger.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: AppTheme.danger,
              ),
              const SizedBox(width: 8),
              const Text(
                'ZONA BAHAYA',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.danger,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Melepas tautan akan menghapus kepemilikan Anda dari perangkat ini. '
            'Data historis tetap tersimpan, tetapi perangkat perlu ditautkan ulang.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isUnpairing ? null : _confirmUnpair,
              icon: _isUnpairing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.danger,
                      ),
                    )
                  : const Icon(Icons.link_off_rounded, size: 17),
              label: Text(
                _isUnpairing
                    ? 'Melepas tautan...'
                    : 'Lepas Tautan Perangkat',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.danger,
                side: const BorderSide(color: AppTheme.danger),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmUnpair() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _UnpairConfirmDialog(
        serialNumber: widget.device.serialNumber,
      ),
    );
    if (confirmed != true) return;

    setState(() => _isUnpairing = true);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .unpairDevice(widget.device.id);
      await ref.read(selectedDeviceIdProvider.notifier).selectDevice(null);
      ref.invalidate(userDevicesProvider);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Perangkat berhasil dilepas tautan.'),
          backgroundColor: AppTheme.success,
        ),
      );
      if (nav.canPop()) nav.pop();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal melepas tautan: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUnpairing = false);
    }
  }
}

class _UnpairConfirmDialog extends StatefulWidget {
  const _UnpairConfirmDialog({required this.serialNumber});
  final String serialNumber;

  @override
  State<_UnpairConfirmDialog> createState() => _UnpairConfirmDialogState();
}

class _UnpairConfirmDialogState extends State<_UnpairConfirmDialog> {
  final _ctrl = TextEditingController();
  bool _matches = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      final m = _ctrl.text.trim().toUpperCase() ==
          widget.serialNumber.toUpperCase();
      if (m != _matches) setState(() => _matches = m);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Konfirmasi Lepas Tautan'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ketik nomor seri perangkat untuk mengonfirmasi:',
            style: TextStyle(fontSize: 14),
          ),
          const SizedBox(height: 8),
          Text(
            widget.serialNumber,
            style: AppTheme.mono(fontSize: 14, color: AppTheme.danger),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              hintText: 'Ketik nomor seri...',
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _matches ? () => Navigator.pop(context, true) : null,
          style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
          child: const Text('Lepas Tautan'),
        ),
      ],
    );
  }
}

// =============================================================================
// REUSABLE WIDGETS
// =============================================================================

BoxDecoration _cardDecoration() {
  return AppTheme.cardDecoration(radius: 14);
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return AquaCardHeader(icon: icon, title: title);
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Icon(icon, size: 14, color: AppTheme.textMuted),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTheme.mono(fontSize: 13, color: AppTheme.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallActionBtn extends StatelessWidget {
  const _SmallActionBtn({
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
    this.disabled = false,
    this.color = AppTheme.primary,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool loading;
  final bool disabled;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        disabled ? AppTheme.textMuted : color;
    return InkWell(
      onTap: disabled || loading ? null : onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: effectiveColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: effectiveColor.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: effectiveColor,
                ),
              )
            else
              Icon(icon, size: 10, color: effectiveColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: effectiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TelemetryPlaceholder extends StatelessWidget {
  const _TelemetryPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      decoration: _cardDecoration(),
      child: const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _EmptyTelemetry extends StatelessWidget {
  const _EmptyTelemetry();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Icon(
            Icons.developer_board_rounded,
            size: 32,
            color: AppTheme.textMuted.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 10),
          const Text(
            'Belum ada data telemetri dari perangkat.\n'
            'Data otomatis muncul saat Jetson Nano aktif mengirim heartbeat.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.danger.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AppTheme.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: AppTheme.danger),
            ),
          ),
        ],
      ),
    );
  }
}
