import 'dart:io';

import 'package:csv/csv.dart' show CsvEncoder;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/aqua_formatters.dart';
import '../../core/widgets/aqua_ui.dart';
import '../../models/aqua_device.dart';
import '../../models/feeding_log.dart';
import '../../providers/aqua_providers.dart';

// =============================================================================
// FEEDING LOG SCREEN — Riwayat & Analitik Pakan
// =============================================================================

/// Enum filter rentang tanggal laporan.
enum _DateRange { today, week, month, all }

/// Enum filter keputusan AI.
enum _AiFilter { all, hungry, full }

class FeedingLogScreen extends ConsumerStatefulWidget {
  const FeedingLogScreen({super.key, required this.device});
  final AquaDevice device;

  @override
  ConsumerState<FeedingLogScreen> createState() => _FeedingLogScreenState();
}

class _FeedingLogScreenState extends ConsumerState<FeedingLogScreen> {
  _DateRange _dateRange = _DateRange.week;
  _AiFilter _aiFilter = _AiFilter.all;
  bool _isExporting = false;

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(feedingLogsProvider(widget.device.id));

    return logsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text(
          'Gagal memuat riwayat: $err',
          style: const TextStyle(color: AppTheme.danger),
          textAlign: TextAlign.center,
        ),
      ),
      data: (allLogs) {
        final filtered = _applyFilters(allLogs);
        return RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(feedingLogsProvider(widget.device.id)),
          color: AppTheme.primary,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              // ── Kartu Ringkasan Bisnis ──────────────────────────────────
              _SummaryCard(device: widget.device, logs: filtered),
              const SizedBox(height: 14),

              // ── Filter Bar ─────────────────────────────────────────────
              _FilterBar(
                dateRange: _dateRange,
                aiFilter: _aiFilter,
                isExporting: _isExporting,
                onDateRangeChanged: (r) => setState(() => _dateRange = r),
                onAiFilterChanged: (f) => setState(() => _aiFilter = f),
                onExport: () => _exportCsv(filtered),
              ),
              const SizedBox(height: 14),

              // ── Daftar Log ─────────────────────────────────────────────
              if (filtered.isEmpty)
                _EmptyState(dateRange: _dateRange, aiFilter: _aiFilter)
              else
                ...filtered.map(
                  (log) => _LogCard(
                    log: log,
                    feedPricePerKg: widget.device.feedPricePerKg,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ── Filter Logic ──────────────────────────────────────────────────────────

  List<FeedingLog> _applyFilters(List<FeedingLog> all) {
    final nowWib = AquaFormatters.toWib(DateTime.now());

    // Filter tanggal
    var result = all.where((log) {
      final logWib = AquaFormatters.toWib(log.recordedAt);
      switch (_dateRange) {
        case _DateRange.today:
          return logWib.year == nowWib.year &&
              logWib.month == nowWib.month &&
              logWib.day == nowWib.day;
        case _DateRange.week:
          return log.recordedAt.isAfter(
            DateTime.now().subtract(const Duration(days: 7)),
          );
        case _DateRange.month:
          return log.recordedAt.isAfter(
            DateTime.now().subtract(const Duration(days: 30)),
          );
        case _DateRange.all:
          return true;
      }
    }).toList();

    // Filter AI
    if (_aiFilter != _AiFilter.all) {
      final target = _aiFilter == _AiFilter.hungry ? 'Hungry' : 'FULL';
      result = result
          .where((log) => log.aiDecision.toLowerCase() == target.toLowerCase())
          .toList();
    }

    return result;
  }

  // ── Ekspor CSV ─────────────────────────────────────────────────────────────

  Future<void> _exportCsv(List<FeedingLog> logs) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final rows = <List<dynamic>>[
        // Header
        [
          'Nama Kolam',
          'Tanggal WIB',
          'Waktu WIB',
          'Sumber Pemicu',
          'Keputusan AI',
          'Total Gram',
          'Jumlah Loop',
          'Akurasi AI (%)',
          'Est. Biaya (Rp)',
        ],
        // Data
        ...logs.map((log) {
          final wib = AquaFormatters.toWib(log.recordedAt);
          final cost = log.estimatedCostRupiah(widget.device.feedPricePerKg);
          return [
            widget.device.pondName,
            '${wib.day.toString().padLeft(2, '0')}/'
                '${wib.month.toString().padLeft(2, '0')}/'
                '${wib.year}',
            '${wib.hour.toString().padLeft(2, '0')}:'
                '${wib.minute.toString().padLeft(2, '0')}:'
                '${wib.second.toString().padLeft(2, '0')}',
            _triggerLabel(log.triggerSource),
            log.aiDecision,
            log.feedGrams,
            log.cycleLoops,
            (log.aiAccuracy * 100).toStringAsFixed(1),
            cost.round(),
          ];
        }),
      ];

      final csv = const CsvEncoder().convert(rows);
      final dir = await getApplicationDocumentsDirectory();
      final nowStr = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .substring(0, 19);
      final file = File(
        '${dir.path}/aquaadapt_log_${widget.device.serialNumber}_$nowStr.csv',
      );
      await file.writeAsString(csv);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Laporan pakan ${widget.device.pondName} — AquaAdapt',
          subject: 'Laporan Pakan ${widget.device.pondName}',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Ekspor gagal: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  String _triggerLabel(String src) {
    switch (src) {
      case 'SCHEDULE':
        return 'Jadwal';
      case 'MANUAL':
        return 'Manual';
      case 'REMOTE_AI':
        return 'Remote AI';
      default:
        return src;
    }
  }
}

// =============================================================================
// KARTU RINGKASAN BISNIS
// =============================================================================

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.device, required this.logs});
  final AquaDevice device;
  final List<FeedingLog> logs;

  @override
  Widget build(BuildContext context) {
    final totalGrams = logs.fold<int>(0, (s, l) => s + l.feedGrams);
    final totalCost = (totalGrams / 1000.0) * device.feedPricePerKg;

    final avgAccuracy = logs.isEmpty
        ? null
        : logs.fold<double>(0, (s, l) => s + l.aiAccuracy) / logs.length;

    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AquaCardHeader(
            icon: Icons.analytics_rounded,
            title: 'RINGKASAN BISNIS',
            trailing: AquaStatusPill(
              label: '${logs.length} log',
              color: AppTheme.textSecondary,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _SummaryTile(
                  label: 'Rata-Rata\nAkurasi AI',
                  value: avgAccuracy != null
                      ? '${(avgAccuracy * 100).toStringAsFixed(1)}%'
                      : '—',
                  color: avgAccuracy != null && avgAccuracy >= 0.75
                      ? AppTheme.success
                      : AppTheme.textMuted,
                  icon: Icons.psychology_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryTile(
                  label: 'Total Pakan\nTerpakai',
                  value: AquaFormatters.formatWeightGrams(totalGrams),
                  color: AppTheme.primary,
                  icon: Icons.inventory_2_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryTile(
                  label: 'Estimasi\nBiaya Pakan',
                  value: AquaFormatters.formatRupiah(totalCost),
                  color: AppTheme.warning,
                  icon: Icons.payments_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              color: AppTheme.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTheme.mono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// FILTER BAR
// =============================================================================

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.dateRange,
    required this.aiFilter,
    required this.isExporting,
    required this.onDateRangeChanged,
    required this.onAiFilterChanged,
    required this.onExport,
  });

  final _DateRange dateRange;
  final _AiFilter aiFilter;
  final bool isExporting;
  final ValueChanged<_DateRange> onDateRangeChanged;
  final ValueChanged<_AiFilter> onAiFilterChanged;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter Tanggal
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterChip(
                label: 'Hari Ini',
                selected: dateRange == _DateRange.today,
                onTap: () => onDateRangeChanged(_DateRange.today),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: '7 Hari',
                selected: dateRange == _DateRange.week,
                onTap: () => onDateRangeChanged(_DateRange.week),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: '30 Hari',
                selected: dateRange == _DateRange.month,
                onTap: () => onDateRangeChanged(_DateRange.month),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: 'Semua',
                selected: dateRange == _DateRange.all,
                onTap: () => onDateRangeChanged(_DateRange.all),
              ),
              const SizedBox(width: 12),
              Container(width: 1, height: 20, color: AppTheme.border),
              const SizedBox(width: 12),
              // Filter AI
              _FilterChip(
                label: 'Semua AI',
                selected: aiFilter == _AiFilter.all,
                onTap: () => onAiFilterChanged(_AiFilter.all),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: 'Hungry',
                selected: aiFilter == _AiFilter.hungry,
                color: AppTheme.warning,
                onTap: () => onAiFilterChanged(_AiFilter.hungry),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: 'Full',
                selected: aiFilter == _AiFilter.full,
                color: AppTheme.success,
                onTap: () => onAiFilterChanged(_AiFilter.full),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Tombol Ekspor
        SizedBox(
          width: double.infinity,
          height: 42,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.primary,
              side: const BorderSide(color: AppTheme.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: isExporting ? null : onExport,
            icon: isExporting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.primary,
                    ),
                  )
                : const Icon(Icons.file_download_rounded, size: 18),
            label: Text(
              isExporting ? 'Memproses CSV...' : 'EKSPOR CSV',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppTheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.withValues(alpha: 0.12) : AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? c : AppTheme.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? c : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// LOG CARD
// =============================================================================

class _LogCard extends StatelessWidget {
  const _LogCard({required this.log, required this.feedPricePerKg});
  final FeedingLog log;
  final int feedPricePerKg;

  @override
  Widget build(BuildContext context) {
    final cost = log.estimatedCostRupiah(feedPricePerKg);
    final timeStr = AquaFormatters.formatDateTimeWib(log.recordedAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: waktu + badge motor
          Row(
            children: [
              Text(
                timeStr,
                style: AppTheme.mono(fontSize: 11, color: AppTheme.textMuted),
              ),
              const Spacer(),
              _MotorBadge(status: log.motorStatus),
            ],
          ),
          const SizedBox(height: 8),
          // Row 2: sumber + keputusan AI + gram
          Row(
            children: [
              _SourceBadge(source: log.triggerSource),
              const SizedBox(width: 8),
              _AiBadge(decision: log.aiDecision),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    AquaFormatters.formatWeightGrams(log.feedGrams),
                    style: AppTheme.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    AquaFormatters.formatRupiah(cost),
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Row 3: loop + akurasi
          Row(
            children: [
              const Icon(
                Icons.repeat_rounded,
                size: 13,
                color: AppTheme.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                '${log.cycleLoops}× loop',
                style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
              ),
              const SizedBox(width: 10),
              Text(
                'Akurasi AI: ${(log.aiAccuracy * 100).toStringAsFixed(1)}%',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MotorBadge extends StatelessWidget {
  const _MotorBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final isOn = status == 'ON';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isOn
            ? AppTheme.success.withValues(alpha: 0.12)
            : AppTheme.textMuted.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: isOn
              ? AppTheme.success.withValues(alpha: 0.4)
              : AppTheme.border,
        ),
      ),
      child: Text(
        'Motor $status',
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: isOn ? AppTheme.success : AppTheme.textMuted,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.source});
  final String source;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (source) {
      'SCHEDULE' => ('JADWAL', AppTheme.primary),
      'MANUAL' => ('MANUAL', AppTheme.warning),
      'REMOTE_AI' => ('AI', AppTheme.success),
      _ => (source, AppTheme.textMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _AiBadge extends StatelessWidget {
  const _AiBadge({required this.decision});
  final String decision;

  @override
  Widget build(BuildContext context) {
    final isHungry = decision.toLowerCase() == 'hungry';
    final color = isHungry ? AppTheme.warning : AppTheme.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        decision,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// =============================================================================
// EMPTY STATE
// =============================================================================

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.dateRange, required this.aiFilter});
  final _DateRange dateRange;
  final _AiFilter aiFilter;

  @override
  Widget build(BuildContext context) {
    final rangeLabel = switch (dateRange) {
      _DateRange.today => 'hari ini',
      _DateRange.week => '7 hari terakhir',
      _DateRange.month => '30 hari terakhir',
      _DateRange.all => 'semua waktu',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(
            Icons.history_rounded,
            size: 48,
            color: AppTheme.textMuted.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(
            'Belum ada riwayat pakan',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tidak ada data untuk filter "$rangeLabel".',
            style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
