import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/aqua_ui.dart';
import '../../models/aqua_device.dart';
import '../../models/feeding_schedule.dart';
import '../../providers/aqua_providers.dart';

// =============================================================================
// SCHEDULER SCREEN — Penjadwal & Kalibrasi
// =============================================================================

class SchedulerScreen extends ConsumerStatefulWidget {
  const SchedulerScreen({super.key, required this.device});
  final AquaDevice device;

  @override
  ConsumerState<SchedulerScreen> createState() => _SchedulerScreenState();
}

class _SchedulerScreenState extends ConsumerState<SchedulerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── TabBar ──────────────────────────────────────────────────────────
        Container(
          color: AppTheme.surface,
          child: TabBar(
            controller: _tabController,
            labelColor: AppTheme.primary,
            unselectedLabelColor: AppTheme.textMuted,
            indicatorColor: AppTheme.primary,
            indicatorWeight: 2,
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            tabs: const [
              Tab(text: 'Jadwal Pakan'),
              Tab(text: 'Kalibrasi & Konfigurasi'),
            ],
          ),
        ),
        // ── TabBarView ───────────────────────────────────────────────────────
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _ScheduleTab(device: widget.device),
              _CalibrationTab(device: widget.device),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 1 — JADWAL PAKAN
// =============================================================================

class _ScheduleTab extends ConsumerWidget {
  const _ScheduleTab({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedulesAsync = ref.watch(feedingSchedulesProvider(device.id));

    return schedulesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text(
          'Gagal memuat jadwal: $err',
          style: const TextStyle(color: AppTheme.danger),
          textAlign: TextAlign.center,
        ),
      ),
      data: (schedules) => RefreshIndicator(
        onRefresh: () async =>
            ref.invalidate(feedingSchedulesProvider(device.id)),
        color: AppTheme.primary,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            // ── Tombol Tambah Jadwal Baru ────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _showScheduleForm(context, ref, null),
                icon: const Icon(Icons.add_circle_outline_rounded, size: 19),
                label: const Text('JADWAL BARU'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ── Matriks Jadwal 7-Hari ────────────────────────────────────
            if (schedules.isNotEmpty) ...[
              const _SectionHeader(
                icon: Icons.view_week_rounded,
                title: 'MATRIKS JADWAL [7-HARI]',
              ),
              const SizedBox(height: 10),
              _WeeklyMatrix(schedules: schedules),
              const SizedBox(height: 20),
            ],

            // ── Daftar Protokol ──────────────────────────────────────────
            _SectionHeader(
              icon: Icons.event_note_rounded,
              title: 'PROTOKOL AKTIF',
              trailing: AquaStatusPill(
                label: '${schedules.where((s) => s.isActive).length} aktif',
                color: AppTheme.primary,
                fontSize: 10.5,
              ),
            ),
            const SizedBox(height: 10),

            if (schedules.isEmpty)
              _EmptyScheduleState(
                onAdd: () => _showScheduleForm(context, ref, null),
              )
            else
              ...schedules.map(
                (s) => _ScheduleCard(
                  schedule: s,
                  device: device,
                  onEdit: () => _showScheduleForm(context, ref, s),
                  onDelete: () => _confirmDelete(context, ref, s),
                  onToggle: (val) => _toggleSchedule(ref, s, val),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Form Tambah / Edit Jadwal ──────────────────────────────────────────────
  Future<void> _showScheduleForm(
    BuildContext context,
    WidgetRef ref,
    FeedingSchedule? existing,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScheduleFormSheet(
        device: device,
        existing: existing,
        onSaved: () => ref.invalidate(feedingSchedulesProvider(device.id)),
      ),
    );
  }

  // ── Konfirmasi Hapus ───────────────────────────────────────────────────────
  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    FeedingSchedule s,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Jadwal?'),
        content: Text(
          'Protokol "${s.protocolCode}" akan dihapus permanen dan Jetson Nano akan '
          'menyinkronkan jadwal terbaru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ref
          .read(deviceRepositoryProvider)
          .deleteSchedule(
            scheduleId: s.id,
            deviceId: s.deviceId,
            triggerSync: true,
          );
      ref.invalidate(feedingSchedulesProvider(device.id));
      messenger.showSnackBar(
        SnackBar(
          content: Text('Jadwal "${s.protocolCode}" berhasil dihapus.'),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal menghapus jadwal: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  // ── Toggle isActive ────────────────────────────────────────────────────────
  Future<void> _toggleSchedule(
    WidgetRef ref,
    FeedingSchedule s,
    bool val,
  ) async {
    try {
      await ref
          .read(deviceRepositoryProvider)
          .updateSchedule(
            scheduleId: s.id,
            deviceId: s.deviceId,
            isActive: val,
            triggerSync: true,
          );
      ref.invalidate(feedingSchedulesProvider(s.deviceId));
    } catch (_) {
      // Revert handled by stream rebuild
    }
  }
}

// =============================================================================
// MATRIKS JADWAL 7-HARI
// =============================================================================

class _WeeklyMatrix extends StatelessWidget {
  const _WeeklyMatrix({required this.schedules});
  final List<FeedingSchedule> schedules;

  @override
  Widget build(BuildContext context) {
    final days = FeedingSchedule.allDays;
    final dayLabels = <String, String>{
      'SEN': 'Sen',
      'SEL': 'Sel',
      'RAB': 'Rab',
      'KAM': 'Kam',
      'JUM': 'Jum',
      'SAB': 'Sab',
      'MIN': 'Min',
    };

    // Map: day -> list of schedules active on that day
    final Map<String, List<FeedingSchedule>> dayMap = {};
    for (final d in days) {
      dayMap[d] = schedules
          .where((s) => s.isActive && s.daysOfWeek.contains(d))
          .toList();
    }

    return Container(
      decoration: AppTheme.cardDecoration(radius: 14),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: days.map((d) {
              final list = dayMap[d] ?? [];
              final isToday = _todayCode() == d;
              return Container(
                width: 72,
                margin: const EdgeInsets.only(right: 6),
                child: Column(
                  children: [
                    // ── Kolom Header hari ──────────────────────────────
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: isToday ? AppTheme.primary : AppTheme.background,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        dayLabels[d] ?? d,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isToday
                              ? Colors.white
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // ── Slot jadwal ────────────────────────────────────
                    if (list.isEmpty)
                      Container(
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppTheme.background,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppTheme.border,
                            style: BorderStyle.solid,
                          ),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.remove_rounded,
                            size: 14,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      )
                    else
                      ...list.map(
                        (s) => Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: AppTheme.primary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            s.scheduleTime,
                            textAlign: TextAlign.center,
                            style: AppTheme.mono(
                              fontSize: 10,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  String _todayCode() {
    final codes = ['MIN', 'SEN', 'SEL', 'RAB', 'KAM', 'JUM', 'SAB'];
    return codes[DateTime.now().weekday % 7];
  }
}

// =============================================================================
// KARTU JADWAL TUNGGAL
// =============================================================================

class _ScheduleCard extends ConsumerWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.device,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  final FeedingSchedule schedule;
  final AquaDevice device;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = schedule;
    final typeColor = switch (s.scheduleType) {
      'Berbasis AI' => AppTheme.success,
      'Perawatan Sistem' => AppTheme.warning,
      _ => AppTheme.primary,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(
        radius: 14,
        borderColor: s.isActive
            ? AppTheme.border
            : AppTheme.border.withValues(alpha: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Row atas: kode + waktu + toggle ───────────────────────────────
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.protocolCode,
                      style: AppTheme.mono(
                        fontSize: 13,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.scheduleTime,
                      style: AppTheme.mono(
                        fontSize: 22,
                        color: s.isActive
                            ? AppTheme.primary
                            : AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: s.isActive,
                onChanged: onToggle,
                activeThumbColor: AppTheme.success,
                activeTrackColor: AppTheme.success.withValues(alpha: 0.3),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Badge tipe + durasi ───────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: typeColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  s.scheduleType,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: typeColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.timer_outlined,
                size: 14,
                color: AppTheme.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                '${s.durationSec} dtk lontar',
                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Badge hari ────────────────────────────────────────────────────
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: FeedingSchedule.allDays.map((d) {
              final active = s.daysOfWeek.contains(d);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: active
                      ? AppTheme.primary.withValues(alpha: 0.12)
                      : AppTheme.background,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: active
                        ? AppTheme.primary.withValues(alpha: 0.4)
                        : AppTheme.border,
                  ),
                ),
                child: Text(
                  d,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: active ? AppTheme.primary : AppTheme.textMuted,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          // ── Tombol Edit & Hapus ──────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded, size: 15),
                label: const Text('Edit'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 15),
                label: const Text('Hapus'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.danger,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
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
// BOTTOM SHEET FORM JADWAL (Tambah / Edit)
// =============================================================================

class _ScheduleFormSheet extends ConsumerStatefulWidget {
  const _ScheduleFormSheet({
    required this.device,
    required this.existing,
    required this.onSaved,
  });

  final AquaDevice device;
  final FeedingSchedule? existing;
  final VoidCallback onSaved;

  @override
  ConsumerState<_ScheduleFormSheet> createState() => _ScheduleFormSheetState();
}

class _ScheduleFormSheetState extends ConsumerState<_ScheduleFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _codeCtrl;
  late TextEditingController _timeCtrl;
  late String _scheduleTime;
  late String _scheduleType;
  late Set<String> _selectedDays;
  late TextEditingController _durationCtrl;
  late bool _isActive;
  bool _isSaving = false;

  static const List<String> _typeOptions = [
    'Berbasis AI',
    'Interval Tetap',
    'Perawatan Sistem',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _codeCtrl = TextEditingController(text: e?.protocolCode ?? '');
    _scheduleTime = e?.scheduleTime ?? '06:00';
    _timeCtrl = TextEditingController(text: _scheduleTime);
    _scheduleType = e?.scheduleType ?? 'Berbasis AI';
    _selectedDays = Set<String>.from(e?.daysOfWeek ?? FeedingSchedule.allDays);
    _durationCtrl = TextEditingController(text: '${e?.durationSec ?? 2}');
    _isActive = e?.isActive ?? true;
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _timeCtrl.dispose();
    _durationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Handle ────────────────────────────────────────────────────
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ── Judul ─────────────────────────────────────────────────────
              Text(
                isEditing ? 'Edit Jadwal' : 'Jadwal Baru',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 20),

              // ── Kode Protokol ─────────────────────────────────────────────
              TextFormField(
                controller: _codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Kode Protokol',
                  hintText: 'PROTO-001',
                  prefixIcon: Icon(Icons.tag_rounded, size: 18),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Kode protokol wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // ── Jam Jadwal (TimePicker) ────────────────────────────────────
              GestureDetector(
                onTap: _pickTime,
                child: AbsorbPointer(
                  child: TextFormField(
                    controller: _timeCtrl,
                    decoration: InputDecoration(
                      labelText: 'Jam Jadwal (WIB)',
                      hintText: _scheduleTime,
                      prefixIcon: const Icon(
                        Icons.schedule_rounded,
                        size: 18,
                      ),
                      suffixIcon: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        child: Text(
                          'WIB',
                          style: AppTheme.mono(
                            fontSize: 13,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ── Tipe Jadwal ───────────────────────────────────────────────
              DropdownButtonFormField<String>(
                initialValue: _scheduleType,
                decoration: const InputDecoration(
                  labelText: 'Tipe Jadwal',
                  prefixIcon: Icon(Icons.view_agenda_outlined, size: 18),
                ),
                items: _typeOptions
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _scheduleType = v);
                },
              ),
              const SizedBox(height: 16),

              // ── Pilih Hari ────────────────────────────────────────────────
              const Text(
                'Hari Aktif',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: FeedingSchedule.allDays.map((d) {
                  final selected = _selectedDays.contains(d);
                  return FilterChip(
                    label: Text(d),
                    selected: selected,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _selectedDays.add(d);
                        } else {
                          _selectedDays.remove(d);
                        }
                      });
                    },
                    selectedColor: AppTheme.primary.withValues(alpha: 0.15),
                    checkmarkColor: AppTheme.primary,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected ? AppTheme.primary : AppTheme.textMuted,
                    ),
                    side: BorderSide(
                      color: selected
                          ? AppTheme.primary.withValues(alpha: 0.5)
                          : AppTheme.border,
                    ),
                    backgroundColor: AppTheme.background,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 0,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // ── Durasi Lontar ─────────────────────────────────────────────
              TextFormField(
                controller: _durationCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Durasi Lontar (detik)',
                  hintText: '1 – 30',
                  prefixIcon: Icon(Icons.timer_outlined, size: 18),
                  suffixText: 'dtk',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n < 1 || n > 30) {
                    return 'Masukkan angka antara 1 – 30';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // ── Status Aktif ──────────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Aktifkan Jadwal Ini',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Switch(
                    value: _isActive,
                    onChanged: (v) => setState(() => _isActive = v),
                    activeThumbColor: AppTheme.success,
                    activeTrackColor: AppTheme.success.withValues(alpha: 0.3),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ── Tombol Simpan ─────────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _isSaving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          isEditing ? 'Simpan Perubahan' : 'Tambah Jadwal',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickTime() async {
    final parts = _scheduleTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 6,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'PILIH JAM JADWAL (WIB)',
    );
    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      setState(() {
        _scheduleTime = '$h:$m';
        _timeCtrl.text = _scheduleTime;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih minimal satu hari aktif.'),
          backgroundColor: AppTheme.warning,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    try {
      final repo = ref.read(deviceRepositoryProvider);
      final days = _selectedDays.toList()
        ..sort(
          (a, b) =>
              FeedingSchedule.allDays.indexOf(a) -
              FeedingSchedule.allDays.indexOf(b),
        );
      final durationSec = int.parse(_durationCtrl.text.trim());
      final code = _codeCtrl.text.trim().toUpperCase();

      if (widget.existing != null) {
        await repo.updateSchedule(
          scheduleId: widget.existing!.id,
          deviceId: widget.device.id,
          protocolCode: code,
          scheduleTime: _scheduleTime,
          scheduleType: _scheduleType,
          daysOfWeek: days,
          durationSec: durationSec,
          isActive: _isActive,
          triggerSync: true,
        );
      } else {
        await repo.createSchedule(
          deviceId: widget.device.id,
          protocolCode: code,
          scheduleTime: _scheduleTime,
          scheduleType: _scheduleType,
          daysOfWeek: days,
          durationSec: durationSec,
          isActive: _isActive,
          triggerSync: true,
        );
      }

      widget.onSaved();
      nav.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.existing != null
                ? 'Jadwal "$code" berhasil diperbarui & disinkronkan.'
                : 'Jadwal "$code" berhasil ditambahkan & disinkronkan.',
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan jadwal: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

// =============================================================================
// TAB 2 — KALIBRASI & KONFIGURASI
// =============================================================================

class _CalibrationTab extends ConsumerStatefulWidget {
  const _CalibrationTab({required this.device});
  final AquaDevice device;

  @override
  ConsumerState<_CalibrationTab> createState() => _CalibrationTabState();
}

class _CalibrationTabState extends ConsumerState<_CalibrationTab> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _dispenseCtrl;
  late TextEditingController _monitorCtrl;
  late TextEditingController _pwmCtrl;
  late TextEditingController _gramsPerSecCtrl;
  late TextEditingController _hopperCapCtrl;
  late TextEditingController _priceCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final d = widget.device;
    _dispenseCtrl = TextEditingController(text: '${d.dispenseDurationSec}');
    _monitorCtrl = TextEditingController(text: '${d.monitorDurationSec}');
    _pwmCtrl = TextEditingController(text: '${d.pwmIntensityPct}');
    _gramsPerSecCtrl = TextEditingController(
      text: '${d.calibrationGramsPerSec}',
    );
    // Hopper ditampilkan & disimpan dalam kg (konversi ke gram saat simpan)
    final capKg = d.hopperCapacityGrams / 1000.0;
    _hopperCapCtrl = TextEditingController(text: capKg.toStringAsFixed(2));
    _priceCtrl = TextEditingController(text: '${d.feedPricePerKg}');
  }

  @override
  void dispose() {
    _dispenseCtrl.dispose();
    _monitorCtrl.dispose();
    _pwmCtrl.dispose();
    _gramsPerSecCtrl.dispose();
    _hopperCapCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  // ── Preview estimasi gram per lontar ──────────────────────────────────────
  double get _estimatedGrams {
    final dur = double.tryParse(_dispenseCtrl.text.trim()) ?? 0;
    final gps =
        double.tryParse(_gramsPerSecCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    return dur * gps;
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          // ── Header Section ─────────────────────────────────────────────────
          const _SectionHeader(
            icon: Icons.tune_rounded,
            title: 'PARAMETER DISPENSER',
          ),
          const SizedBox(height: 10),
          AquaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Durasi Lontar ────────────────────────────────────────
                _CalibField(
                  controller: _dispenseCtrl,
                  label: 'Durasi Lontar',
                  hint: '1 – 30',
                  suffix: 'dtk',
                  icon: Icons.timer_outlined,
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 1 || n > 30) {
                      return 'Masukkan 1 – 30 detik';
                    }
                    return null;
                  },
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),

                // ── Preview estimasi gram ────────────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Estimasi per lontar: '
                          '${_estimatedGrams.toStringAsFixed(1)} gram',
                          style: AppTheme.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Durasi Monitor ───────────────────────────────────────
                _CalibField(
                  controller: _monitorCtrl,
                  label: 'Durasi Monitor AI',
                  hint: '5 – 120',
                  suffix: 'dtk',
                  icon: Icons.visibility_outlined,
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 5 || n > 120) {
                      return 'Masukkan 5 – 120 detik';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // ── PWM Intensity ────────────────────────────────────────
                _CalibField(
                  controller: _pwmCtrl,
                  label: 'Intensitas PWM Motor',
                  hint: '20 – 100',
                  suffix: '%',
                  icon: Icons.speed_rounded,
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 20 || n > 100) {
                      return 'Masukkan 20 – 100%';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // ── Kalibrasi Gram/Detik ─────────────────────────────────
                _CalibField(
                  controller: _gramsPerSecCtrl,
                  label: 'Kalibrasi Gram/Detik',
                  hint: 'misal 37.5',
                  suffix: 'g/dtk',
                  icon: Icons.scale_rounded,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) {
                    final n = double.tryParse(
                      (v ?? '').trim().replaceAll(',', '.'),
                    );
                    if (n == null || n <= 0) {
                      return 'Masukkan nilai positif, misal 37.5';
                    }
                    return null;
                  },
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Manajemen Stok Hopper ──────────────────────────────────────────
          const _SectionHeader(
            icon: Icons.inventory_2_rounded,
            title: 'MANAJEMEN STOK HOPPER',
          ),
          const SizedBox(height: 10),
          AquaCard(
            child: Column(
              children: [
                _CalibField(
                  controller: _hopperCapCtrl,
                  label: 'Kapasitas Hopper',
                  hint: 'misal 10.0',
                  suffix: 'kg',
                  icon: Icons.inventory_2_outlined,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) {
                    final n = double.tryParse(
                      (v ?? '').trim().replaceAll(',', '.'),
                    );
                    if (n == null || n <= 0) {
                      return 'Kapasitas harus lebih dari 0 kg';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.warning.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: AppTheme.warning,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Gunakan tombol "Isi Ulang Pakan" di halaman Ringkasan '
                          'untuk memperbarui sisa pakan aktual.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF92400E),
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Harga Pakan ────────────────────────────────────────────────────
          const _SectionHeader(
            icon: Icons.payments_outlined,
            title: 'ESTIMASI BIAYA PAKAN',
          ),
          const SizedBox(height: 10),
          AquaCard(
            child: _CalibField(
              controller: _priceCtrl,
              label: 'Harga Pakan per Kg',
              hint: 'misal 14000',
              suffix: 'Rp/kg',
              icon: Icons.payments_outlined,
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                if (n == null || n <= 0) {
                  return 'Masukkan harga valid (Rp)';
                }
                return null;
              },
            ),
          ),
          const SizedBox(height: 24),

          // ── Tombol Simpan Konfigurasi ──────────────────────────────────────
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _saveCalibration,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 18),
              label: Text(_isSaving ? 'Menyimpan...' : 'Simpan Konfigurasi'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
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

  Future<void> _saveCalibration() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final capKg = double.parse(_hopperCapCtrl.text.trim().replaceAll(',', '.'));
      final capGrams = (capKg * 1000).round();

      await ref
          .read(deviceRepositoryProvider)
          .updateDeviceConfig(
            widget.device.id,
            dispenseDurationSec: int.parse(_dispenseCtrl.text.trim()),
            monitorDurationSec: int.parse(_monitorCtrl.text.trim()),
            pwmIntensityPct: int.parse(_pwmCtrl.text.trim()),
            calibrationGramsPerSec: double.parse(
              _gramsPerSecCtrl.text.trim().replaceAll(',', '.'),
            ),
            hopperCapacityGrams: capGrams,
            feedPricePerKg: int.parse(_priceCtrl.text.trim()),
          );

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Konfigurasi berhasil disimpan ke perangkat.'),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan konfigurasi: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

// =============================================================================
// REUSABLE WIDGETS
// =============================================================================

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    this.trailing,
  });
  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AquaCardHeader(
      icon: icon,
      title: title,
      trailing: trailing,
    );
  }
}

class _CalibField extends StatelessWidget {
  const _CalibField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.suffix,
    required this.icon,
    this.keyboardType = TextInputType.number,
    this.validator,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final String suffix;
  final IconData icon;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 18),
        suffixText: suffix,
      ),
      validator: validator,
    );
  }
}

class _EmptyScheduleState extends StatelessWidget {
  const _EmptyScheduleState({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(
            Icons.calendar_month_rounded,
            size: 48,
            color: AppTheme.textMuted.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          const Text(
            'Belum ada jadwal pakan',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tambahkan jadwal baru untuk mengotomatiskan\npemberian pakan kolam Anda.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textMuted,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Tambah Jadwal Pertama'),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.primary,
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
