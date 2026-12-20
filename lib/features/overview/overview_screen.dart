import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/aqua_formatters.dart';
import '../../core/utils/supabase_error_mapper.dart';
import '../../core/widgets/aqua_ui.dart';
import '../../models/aqua_device.dart';
import '../../models/feeding_log.dart';
import '../../models/feeding_schedule.dart';
import '../../models/hardware_telemetry.dart';
import '../../providers/aqua_providers.dart';

// =============================================================================
// HALAMAN RINGKASAN (OVERVIEW KOMERSIAL)
// =============================================================================

class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key, required this.device});

  final AquaDevice device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedulesAsync = ref.watch(feedingSchedulesProvider(device.id));
    final logsAsync = ref.watch(feedingLogsProvider(device.id));
    final telemetryAsync = ref.watch(hardwareTelemetryProvider(device.id));

    return RefreshIndicator(
      color: AppTheme.primary,
      onRefresh: () async {
        ref.invalidate(userDevicesProvider);
        ref.invalidate(feedingSchedulesProvider(device.id));
        ref.invalidate(feedingLogsProvider(device.id));
        ref.invalidate(hardwareTelemetryProvider(device.id));
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          // 1. Hero Header Kolam
          _OverviewHeader(device: device),
          const SizedBox(height: 14),

          // 2. 3 KPI Card Responsif
          schedulesAsync.when(
            data: (schedules) => _KpiRow(device: device, schedules: schedules),
            loading: () => _KpiRow(device: device, schedules: const []),
            error: (_, _) => _KpiRow(device: device, schedules: const []),
          ),
          const SizedBox(height: 14),

          // 3. Kartu Keputusan AI Terkini
          _AiDecisionCard(device: device),
          const SizedBox(height: 14),

          // 4. Kartu Stok Ember Pakan (Hopper)
          _HopperCard(device: device),
          const SizedBox(height: 14),

          // 5. Kartu Jadwal Hari Ini
          schedulesAsync.when(
            data: (schedules) => _TodayScheduleCard(schedules: schedules),
            loading: () =>
                const _CardShimmer(label: 'Memuat jadwal hari ini...'),
            error: (_, _) =>
                const _CardShimmer(label: 'Gagal memuat jadwal.'),
          ),
          const SizedBox(height: 14),

          // 6. Kartu Aktivitas Hari Ini
          logsAsync.when(
            data: (logs) => _TodayActivityCard(
              logs: _todayLogs(logs),
              feedPricePerKg: device.feedPricePerKg,
            ),
            loading: () =>
                const _CardShimmer(label: 'Memuat aktivitas hari ini...'),
            error: (_, _) =>
                const _CardShimmer(label: 'Gagal memuat aktivitas.'),
          ),
          const SizedBox(height: 14),

          // 7. Grafik Konsumsi Pakan 7 Hari
          logsAsync.when(
            data: (logs) => _WeeklyChartCard(logs: logs),
            loading: () =>
                const _CardShimmer(label: 'Memuat grafik 7 hari...'),
            error: (_, _) =>
                const _CardShimmer(label: 'Gagal memuat grafik.'),
          ),
          const SizedBox(height: 14),

          // 8. Status Koneksi & Komponen
          telemetryAsync.when(
            data: (telem) =>
                _HardwareStatusCard(device: device, telemetry: telem),
            loading: () =>
                _HardwareStatusCard(device: device, telemetry: null),
            error: (_, _) =>
                _HardwareStatusCard(device: device, telemetry: null),
          ),
        ],
      ),
    );
  }

  List<FeedingLog> _todayLogs(List<FeedingLog> all) {
    final nowWib = AquaFormatters.toWib(DateTime.now());
    return all.where((log) {
      final logWib = AquaFormatters.toWib(log.recordedAt);
      return logWib.year == nowWib.year &&
          logWib.month == nowWib.month &&
          logWib.day == nowWib.day;
    }).toList();
  }
}

// =============================================================================
// HERO HEADER KOLAM
// =============================================================================

class _OverviewHeader extends StatelessWidget {
  const _OverviewHeader({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context) {
    final now = AquaFormatters.toWib(DateTime.now());
    final dayName = DateFormat('EEEE', 'id_ID').format(now);
    final dateStr = DateFormat('d MMMM yyyy', 'id_ID').format(now);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF0F9FF), Color(0xFFFFFFFF)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.primary.withValues(alpha: 0.22),
        ),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.today_rounded,
                size: 14,
                color: AppTheme.primaryDark,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$dayName, $dateStr',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AquaStatusPill(
                label: device.isOnline ? 'ONLINE' : 'OFFLINE',
                color: device.isOnline
                    ? AppTheme.success
                    : AppTheme.textMuted,
                showDot: true,
                fontSize: 10,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.pondName,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.set_meal_rounded,
                          size: 13,
                          color: AppTheme.primary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Budidaya ${device.fishType}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  device.serialNumber,
                  style: AppTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 3 KPI CARDS
// =============================================================================

class _NextScheduleInfo {
  final String time;
  final String? note;
  const _NextScheduleInfo(this.time, [this.note]);
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.device, required this.schedules});

  final AquaDevice device;
  final List<FeedingSchedule> schedules;

  @override
  Widget build(BuildContext context) {
    final nextInfo = _nextActiveSchedule(schedules);
    final feederLabel = device.isEmergencyStop
        ? 'DARURAT'
        : device.isOnline
        ? device.feederStatus
        : 'OFFLINE';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _KpiCard(
              label: 'KONDISI IKAN',
              value: device.fishCondition,
              color: _fishConditionColor(device.fishCondition),
              icon: Icons.set_meal_rounded,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _KpiCard(
              label: 'FEEDER',
              value: feederLabel,
              color: _feederStatusColor(device.feederStatus, device.isOnline),
              icon: Icons.inventory_2_rounded,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _KpiCard(
              label: 'JADWAL',
              value: nextInfo?.time ?? '—',
              subtitle: nextInfo?.note,
              color: nextInfo != null ? AppTheme.primary : AppTheme.textMuted,
              icon: Icons.schedule_rounded,
            ),
          ),
        ],
      ),
    );
  }

  _NextScheduleInfo? _nextActiveSchedule(List<FeedingSchedule> schedules) {
    if (schedules.isEmpty) return null;

    final nowWib = AquaFormatters.toWib(DateTime.now());
    final nowMinutes = nowWib.hour * 60 + nowWib.minute;
    final todayCode = _wibWeekdayCode(nowWib.weekday);

    final todaySchedules = schedules
        .where((s) => s.isActive && s.daysOfWeek.contains(todayCode))
        .toList();

    FeedingSchedule? nearest;
    int nearestMinutes = 9999;

    for (final s in todaySchedules) {
      final parts = s.scheduleTime.split(':');
      if (parts.length < 2) continue;
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      final schedMinutes = h * 60 + m;
      if (schedMinutes > nowMinutes && schedMinutes < nearestMinutes) {
        nearestMinutes = schedMinutes;
        nearest = s;
      }
    }

    if (nearest == null && todaySchedules.isNotEmpty) {
      todaySchedules.sort((a, b) => a.scheduleTime.compareTo(b.scheduleTime));
      return _NextScheduleInfo(todaySchedules.first.scheduleTime, 'Besok');
    }

    if (nearest != null) {
      return _NextScheduleInfo(nearest.scheduleTime, 'Hari ini');
    }

    final anyActive = schedules.where((s) => s.isActive).toList()
      ..sort((a, b) => a.scheduleTime.compareTo(b.scheduleTime));
    if (anyActive.isNotEmpty) {
      return _NextScheduleInfo(anyActive.first.scheduleTime, 'Terjadwal');
    }
    return null;
  }

  String _wibWeekdayCode(int weekday) {
    const codes = ['SEN', 'SEL', 'RAB', 'KAM', 'JUM', 'SAB', 'MIN'];
    return codes[(weekday - 1).clamp(0, 6)];
  }

  Color _fishConditionColor(String condition) {
    switch (condition) {
      case 'HUNGRY':
        return AppTheme.warning;
      case 'FULL':
        return AppTheme.success;
      case 'MONITORING':
        return AppTheme.primary;
      default:
        return AppTheme.textSecondary;
    }
  }

  Color _feederStatusColor(String status, bool isOnline) {
    if (status == 'EMERGENCY_STOP') return AppTheme.danger;
    if (!isOnline) return AppTheme.textMuted;
    switch (status) {
      case 'FEEDING':
        return AppTheme.success;
      case 'MONITORING':
        return AppTheme.primary;
      default:
        return AppTheme.textSecondary;
    }
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.subtitle,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
      decoration: AppTheme.cardDecoration(radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 13, color: color),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textMuted,
                    letterSpacing: 0.4,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTheme.mono(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: color,
              ),
              maxLines: 1,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 10,
                color: AppTheme.textMuted,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// KEPUTUSAN AI TERKINI
// =============================================================================

class _AiDecisionCard extends StatelessWidget {
  const _AiDecisionCard({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context) {
    final badgeColor = _conditionColor(device.fishCondition);
    final confidencePct = (device.aiConfidence * 100).toStringAsFixed(1);

    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AquaCardHeader(
            icon: Icons.psychology_rounded,
            title: 'KEPUTUSAN AI TERKINI',
            accentColor: AppTheme.primary,
            trailing: AquaStatusPill(
              label: device.fishCondition,
              color: badgeColor,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            device.aiDecision,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.analytics_outlined,
                  size: 14,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Confidence:',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                const SizedBox(width: 5),
                Text(
                  '$confidencePct%',
                  style: AppTheme.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryDark,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    AquaFormatters.formatRelativeWib(device.updatedAt),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _conditionColor(String c) {
    switch (c) {
      case 'HUNGRY':
        return AppTheme.warning;
      case 'FULL':
        return AppTheme.success;
      case 'MONITORING':
        return AppTheme.primary;
      default:
        return AppTheme.textMuted;
    }
  }
}

// =============================================================================
// STOK EMBER PAKAN (HOPPER)
// =============================================================================

class _HopperCard extends ConsumerStatefulWidget {
  const _HopperCard({required this.device});
  final AquaDevice device;

  @override
  ConsumerState<_HopperCard> createState() => _HopperCardState();
}

class _HopperCardState extends ConsumerState<_HopperCard> {
  bool _isRefilling = false;

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final pct = device.hopperPercentage;
    final remainKg = device.hopperRemainingGrams / 1000.0;
    final totalKg = device.hopperCapacityGrams / 1000.0;
    final pctInt = (pct * 100).round();

    final barColor = pct <= 0.15
        ? AppTheme.danger
        : pct <= 0.30
        ? AppTheme.warning
        : AppTheme.success;

    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AquaCardHeader(
            icon: Icons.inventory_2_rounded,
            title: 'STOK EMBER PAKAN (HOPPER)',
            accentColor: barColor,
            trailing: Text(
              '$pctInt%',
              style: AppTheme.mono(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: barColor,
              ),
            ),
          ),
          const SizedBox(height: 14),

          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 12,
              backgroundColor: AppTheme.border.withValues(alpha: 0.7),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Icon(
                pct <= 0.15
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline_rounded,
                size: 15,
                color: barColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  pct <= 0.15
                      ? 'STOK KRITIS! Segera isi ulang pakan.'
                      : pct <= 0.30
                      ? 'Stok pakan mulai menipis.'
                      : 'Stok pakan mencukupi.',
                  style: TextStyle(
                    fontSize: 12,
                    color: barColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${_fmtKg(remainKg)} / ${_fmtKg(totalKg)}',
                style: AppTheme.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: _isRefilling ? null : () => _showRefillDialog(context),
              icon: _isRefilling
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(_isRefilling ? 'Memproses...' : 'Isi Ulang Pakan'),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtKg(double kg) {
    if (kg >= 1) {
      return '${kg.toStringAsFixed(2)} kg';
    }
    return '${(kg * 1000).toStringAsFixed(0)} g';
  }

  Future<void> _showRefillDialog(BuildContext context) async {
    final device = widget.device;
    final gramsController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool useFullPreset = false;
    final messenger = ScaffoldMessenger.of(context);

    final result = await showDialog<int?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Isi Ulang Pakan',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Kapasitas penuh: ${_fmtKg(device.hopperCapacityGrams / 1000.0)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 14),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Penuh (100%) — Reset ke kapasitas maksimal',
                    style: TextStyle(fontSize: 13),
                  ),
                  value: useFullPreset,
                  onChanged: (v) => setS(() => useFullPreset = v ?? false),
                  activeColor: AppTheme.primary,
                ),
                if (!useFullPreset) ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: gramsController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Berat pakan yang diisi',
                      hintText: 'misal: 5000 (gram) atau 5.0 (kg)',
                      suffixText: 'gram / kg',
                    ),
                    validator: (v) {
                      if (useFullPreset) return null;
                      final val = v?.trim() ?? '';
                      if (val.isEmpty) return 'Masukkan berat pakan.';
                      final num = double.tryParse(val.replaceAll(',', '.'));
                      if (num == null || num <= 0) {
                        return 'Angka tidak valid.';
                      }
                      return null;
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Batal',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                if (!useFullPreset &&
                    !(formKey.currentState?.validate() ?? false)) {
                  return;
                }
                if (useFullPreset) {
                  Navigator.pop(ctx, device.hopperCapacityGrams);
                } else {
                  final raw = gramsController.text.trim().replaceAll(',', '.');
                  final val = double.tryParse(raw) ?? 0;
                  final grams = val < 500 ? (val * 1000).round() : val.round();
                  Navigator.pop(ctx, grams);
                }
              },
              child: const Text('Simpan Isi Ulang'),
            ),
          ],
        ),
      ),
    );

    if (result != null && result > 0 && mounted) {
      setState(() => _isRefilling = true);
      try {
        await ref
            .read(deviceRepositoryProvider)
            .refillHopper(deviceId: widget.device.id, grams: result);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Isi ulang berhasil: ${AquaFormatters.formatWeightGrams(result)}',
            ),
            backgroundColor: AppTheme.success,
          ),
        );
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(SupabaseErrorMapper.toUserMessage(e)),
            backgroundColor: AppTheme.danger,
          ),
        );
      } finally {
        if (mounted) setState(() => _isRefilling = false);
      }
    }
  }
}

// =============================================================================
// JADWAL HARI INI
// =============================================================================

class _TodayScheduleCard extends StatelessWidget {
  const _TodayScheduleCard({required this.schedules});
  final List<FeedingSchedule> schedules;

  @override
  Widget build(BuildContext context) {
    final todayCode = _wibWeekdayCode(
      AquaFormatters.toWib(DateTime.now()).weekday,
    );

    final todayActive =
        schedules
            .where((s) => s.isActive && s.daysOfWeek.contains(todayCode))
            .toList()
          ..sort((a, b) => a.scheduleTime.compareTo(b.scheduleTime));

    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AquaCardHeader(
            icon: Icons.calendar_month_rounded,
            title: 'JADWAL HARI INI',
            accentColor: AppTheme.primary,
            trailing: AquaStatusPill(
              label: '${todayActive.length} jadwal',
              color: AppTheme.textSecondary,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 12),
          if (todayActive.isEmpty)
            const _EmptyHint(text: 'Belum ada jadwal aktif untuk hari ini.')
          else
            ...todayActive.map((s) => _ScheduleRow(schedule: s)),
        ],
      ),
    );
  }

  String _wibWeekdayCode(int weekday) {
    const codes = ['SEN', 'SEL', 'RAB', 'KAM', 'JUM', 'SAB', 'MIN'];
    return codes[(weekday - 1).clamp(0, 6)];
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.schedule});
  final FeedingSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final isOnline = schedule.status == 'ONLINE';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: isOnline ? AppTheme.success : AppTheme.textMuted,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            schedule.scheduleTime,
            style: AppTheme.mono(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              schedule.scheduleType,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppTheme.border),
            ),
            child: Text(
              '${schedule.durationSec} dtk',
              style: AppTheme.mono(
                fontSize: 10.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// AKTIVITAS HARI INI
// =============================================================================

class _TodayActivityCard extends StatelessWidget {
  const _TodayActivityCard({required this.logs, required this.feedPricePerKg});

  final List<FeedingLog> logs;
  final int feedPricePerKg;

  @override
  Widget build(BuildContext context) {
    final totalGrams = logs.fold<int>(0, (s, l) => s + l.feedGrams);
    final totalCost = (totalGrams / 1000.0) * feedPricePerKg;

    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AquaCardHeader(
            icon: Icons.history_rounded,
            title: 'AKTIVITAS HARI INI',
            accentColor: AppTheme.success,
            trailing: logs.isNotEmpty
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        AquaFormatters.formatWeightGrams(totalGrams),
                        style: AppTheme.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                      Text(
                        AquaFormatters.formatRupiah(totalCost),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  )
                : null,
          ),
          const SizedBox(height: 12),
          if (logs.isEmpty)
            const _EmptyHint(
              text: 'Belum ada aktivitas pemberian pakan hari ini.',
            )
          else
            ...logs
                .take(5)
                .map(
                  (log) =>
                      _ActivityRow(log: log, feedPricePerKg: feedPricePerKg),
                ),
          if (logs.length > 5) ...[
            const SizedBox(height: 6),
            Center(
              child: Text(
                '+ ${logs.length - 5} aktivitas lainnya',
                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.log, required this.feedPricePerKg});
  final FeedingLog log;
  final int feedPricePerKg;

  @override
  Widget build(BuildContext context) {
    final timeStr = AquaFormatters.formatTimeWib(log.recordedAt);
    final cost = log.estimatedCostRupiah(feedPricePerKg);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _sourceBg(log.triggerSource),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              _sourceLabel(log.triggerSource),
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: _sourceFg(log.triggerSource),
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            timeStr,
            style: AppTheme.mono(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const Spacer(),
          Text(
            AquaFormatters.formatWeightGrams(log.feedGrams),
            style: AppTheme.mono(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            AquaFormatters.formatRupiah(cost),
            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }

  String _sourceLabel(String src) {
    switch (src) {
      case 'SCHEDULE':
        return 'JADWAL';
      case 'MANUAL':
        return 'MANUAL';
      case 'REMOTE_AI':
        return 'AI';
      default:
        return src;
    }
  }

  Color _sourceBg(String src) {
    switch (src) {
      case 'SCHEDULE':
        return AppTheme.primary.withValues(alpha: 0.1);
      case 'MANUAL':
        return AppTheme.warning.withValues(alpha: 0.12);
      case 'REMOTE_AI':
        return AppTheme.success.withValues(alpha: 0.1);
      default:
        return AppTheme.border;
    }
  }

  Color _sourceFg(String src) {
    switch (src) {
      case 'SCHEDULE':
        return AppTheme.primaryDark;
      case 'MANUAL':
        return AppTheme.warning;
      case 'REMOTE_AI':
        return AppTheme.success;
      default:
        return AppTheme.textMuted;
    }
  }
}

// =============================================================================
// GRAFIK KONSUMSI PAKAN 7 HARI
// =============================================================================

class _WeeklyChartCard extends StatefulWidget {
  const _WeeklyChartCard({required this.logs});
  final List<FeedingLog> logs;

  @override
  State<_WeeklyChartCard> createState() => _WeeklyChartCardState();
}

class _WeeklyChartCardState extends State<_WeeklyChartCard> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final data = _buildWeekData(widget.logs);
    final maxGrams = data.map((d) => d.grams).fold<double>(0, math.max);
    final maxY = maxGrams > 0 ? (maxGrams * 1.25).ceilToDouble() : 500.0;

    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AquaCardHeader(
            icon: Icons.bar_chart_rounded,
            title: 'KONSUMSI PAKAN 7 HARI',
            accentColor: AppTheme.primary,
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 165,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                barTouchData: BarTouchData(
                  touchCallback: (event, response) {
                    if (event is FlTapUpEvent || event is FlLongPressEnd) {
                      setState(() => _touchedIndex = -1);
                      return;
                    }
                    final index = response?.spot?.touchedBarGroupIndex ?? -1;
                    if (index != _touchedIndex) {
                      setState(() => _touchedIndex = index);
                    }
                  },
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) =>
                        AppTheme.textPrimary.withValues(alpha: 0.92),
                    getTooltipItem: (group, _, rod, _) {
                      final d = data[group.x];
                      return BarTooltipItem(
                        '${d.label}\n',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                        children: [
                          TextSpan(
                            text: AquaFormatters.formatWeightGrams(d.grams),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= data.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            data[i].label,
                            style: TextStyle(
                              fontSize: 10,
                              color: i == _touchedIndex
                                  ? AppTheme.primary
                                  : AppTheme.textMuted,
                              fontWeight: i == _touchedIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: maxY / 4,
                      getTitlesWidget: (value, _) => Text(
                        value >= 1000
                            ? '${(value / 1000).toStringAsFixed(1)}kg'
                            : '${value.toInt()}g',
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: AppTheme.border,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: data.asMap().entries.map((entry) {
                  final i = entry.key;
                  final d = entry.value;
                  final isTouched = i == _touchedIndex;
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: d.grams > 0 ? d.grams : 0,
                        color: isTouched
                            ? AppTheme.primaryDark
                            : AppTheme.primary.withValues(alpha: 0.75),
                        width: 22,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<_DayData> _buildWeekData(List<FeedingLog> logs) {
    final nowWib = AquaFormatters.toWib(DateTime.now());
    const dayLabels = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];

    return List.generate(7, (i) {
      final day = nowWib.subtract(Duration(days: 6 - i));
      final total = logs
          .where((log) {
            final logWib = AquaFormatters.toWib(log.recordedAt);
            return logWib.year == day.year &&
                logWib.month == day.month &&
                logWib.day == day.day;
          })
          .fold<double>(0, (s, l) => s + l.feedGrams);

      final label = dayLabels[day.weekday % 7];
      return _DayData(label: label, grams: total);
    });
  }
}

class _DayData {
  final String label;
  final double grams;
  const _DayData({required this.label, required this.grams});
}

// =============================================================================
// STATUS KONEKSI & KOMPONEN
// =============================================================================

class _HardwareStatusCard extends StatelessWidget {
  const _HardwareStatusCard({required this.device, required this.telemetry});

  final AquaDevice device;
  final HardwareTelemetry? telemetry;

  @override
  Widget build(BuildContext context) {
    final t = telemetry;
    final lastHb = device.lastHeartbeatAt;

    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AquaCardHeader(
            icon: Icons.developer_board_rounded,
            title: 'STATUS KONEKSI & KOMPONEN',
            accentColor: AppTheme.primaryDark,
          ),
          const SizedBox(height: 12),

          _StatusRow(
            label: 'Last Heartbeat',
            value: AquaFormatters.formatRelativeWib(lastHb),
            isOk: device.isOnline,
            mono: false,
          ),

          _StatusRow(
            label: 'Jetson Nano',
            value: device.isOnline
                ? (t != null
                      ? 'CPU ${t.cpuTemp.toStringAsFixed(1)}°C · '
                            'RAM ${(t.ramUsagePercentage * 100).toStringAsFixed(0)}%'
                      : 'ONLINE')
                : 'OFFLINE',
            isOk: device.isOnline,
            mono: true,
          ),

          if (t != null)
            _StatusRow(
              label: 'Kamera',
              value: t.cameraStatus == 'ONLINE'
                  ? '${t.cameraFps.toStringAsFixed(1)} FPS · ${t.cameraResolution}'
                  : t.cameraStatus,
              isOk: t.cameraStatus == 'ONLINE',
              mono: true,
            )
          else
            _StatusRow(
              label: 'Kamera',
              value: device.isOnline ? 'MENUNGGU DATA' : 'OFFLINE',
              isOk: false,
              mono: true,
            ),

          if (t != null)
            _StatusRow(
              label: 'Motor DC',
              value: device.feederStatus == 'FEEDING'
                  ? 'AKTIF · ${t.motorRpm} RPM · ${t.motorVoltage.toStringAsFixed(1)}V'
                  : 'STANDBY',
              isOk: device.feederStatus != 'EMERGENCY_STOP',
              mono: true,
            )
          else
            _StatusRow(
              label: 'Motor DC',
              value: device.feederStatus,
              isOk: device.feederStatus != 'EMERGENCY_STOP',
              mono: true,
            ),

          _StatusRow(
            label: 'Firmware',
            value: device.firmwareVersion,
            isOk: true,
            mono: true,
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.label,
    required this.value,
    required this.isOk,
    this.mono = false,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isOk;
  final bool mono;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 9),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: isOk ? AppTheme.success : AppTheme.danger,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 102,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: mono
                ? Text(
                    value,
                    style: AppTheme.mono(
                      fontSize: 11,
                      color: isOk ? AppTheme.textPrimary : AppTheme.danger,
                    ),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  )
                : Text(
                    value,
                    style: TextStyle(
                      fontSize: 12,
                      color: isOk ? AppTheme.textPrimary : AppTheme.danger,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// SHARED HELPER WIDGETS
// =============================================================================

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          color: AppTheme.textMuted,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

class _CardShimmer extends StatelessWidget {
  const _CardShimmer({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return AquaCard(
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }
}
