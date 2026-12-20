import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/aqua_formatters.dart';
import '../../models/aqua_device.dart';
import '../../providers/aqua_providers.dart';
import '../ai_monitor/ai_monitor_screen.dart';
import '../auth/profile_sheet.dart';
import '../feeding_log/feeding_log_screen.dart';
import '../hardware/hardware_screen.dart';
import '../overview/overview_screen.dart';
import '../pairing/pair_device_screen.dart';
import '../scheduler/scheduler_screen.dart';
import 'empty_device_state.dart';

/// Tab index untuk BottomNavigationBar.
enum _ShellTab { overview, aiMonitor, history, scheduler, hardware }

/// App Shell multi-kolam AquaAdapt:
/// - AppBar dengan Pond Switcher Dropdown pill + tombol Emergency Stop + ikon Profil
/// - Banner EMERGENCY_STOP (merah) & banner OFFLINE (amber lembut)
/// - Bottom NavigationBar 5 tab dengan ikon Material Rounded bawaan Flutter
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  _ShellTab _currentTab = _ShellTab.overview;
  bool _isEmergencyLoading = false;

  @override
  Widget build(BuildContext context) {
    final devicesAsync = ref.watch(userDevicesProvider);
    final activeDeviceAsync = ref.watch(activeDeviceAsyncProvider);

    return devicesAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Gagal memuat daftar perangkat:\n$err',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.danger, fontSize: 14),
            ),
          ),
        ),
      ),
      data: (devices) {
        if (devices.isEmpty) {
          return const EmptyDeviceState();
        }

        final activeDevice = activeDeviceAsync.asData?.value ?? devices.first;
        final isEmergency = activeDevice.isEmergencyStop;
        final isOffline = !activeDevice.isOnline;

        return Scaffold(
          backgroundColor: AppTheme.background,
          appBar: _buildAppBar(devices, activeDevice, isEmergency),
          body: Column(
            children: [
              if (isEmergency)
                _EmergencyBanner(
                  deviceId: activeDevice.id,
                  isLoading: _isEmergencyLoading,
                  onReset: () => _sendEmergencyReset(activeDevice.id),
                ),
              if (!isEmergency && isOffline)
                _OfflineBanner(device: activeDevice),
              Expanded(child: _buildBody(activeDevice)),
            ],
          ),
          bottomNavigationBar: _buildBottomNav(),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    List<AquaDevice> devices,
    AquaDevice activeDevice,
    bool isEmergency,
  ) {
    return AppBar(
      titleSpacing: 14,
      title: _PondSwitcherDropdown(
        devices: devices,
        activeDevice: activeDevice,
      ),
      actions: [
        if (!isEmergency)
          _EmergencyStopButton(
            deviceId: activeDevice.id,
            isLoading: _isEmergencyLoading,
            onPressed: () => _confirmEmergencyStop(activeDevice.id),
          ),
        IconButton(
          tooltip: 'Profil Pembudidaya',
          icon: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppTheme.primary.withValues(alpha: 0.25),
              ),
            ),
            child: const Icon(
              Icons.person_outline_rounded,
              size: 19,
              color: AppTheme.primaryDark,
            ),
          ),
          onPressed: () => ProfileSheet.show(context),
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _buildBody(AquaDevice activeDevice) {
    switch (_currentTab) {
      case _ShellTab.overview:
        return OverviewScreen(device: activeDevice);
      case _ShellTab.aiMonitor:
        return AiMonitorScreen(device: activeDevice);
      case _ShellTab.history:
        return FeedingLogScreen(device: activeDevice);
      case _ShellTab.scheduler:
        return SchedulerScreen(device: activeDevice);
      case _ShellTab.hardware:
        return HardwareScreen(device: activeDevice);
    }
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(
          top: BorderSide(color: AppTheme.border, width: 1),
        ),
      ),
      child: NavigationBar(
        selectedIndex: _ShellTab.values.indexOf(_currentTab),
        onDestinationSelected: (i) =>
            setState(() => _currentTab = _ShellTab.values[i]),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Ringkasan',
          ),
          NavigationDestination(
            icon: Icon(Icons.videocam_outlined),
            selectedIcon: Icon(Icons.videocam_rounded),
            label: 'Monitor AI',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Jadwal',
          ),
          NavigationDestination(
            icon: Icon(Icons.developer_board_outlined),
            selectedIcon: Icon(Icons.developer_board_rounded),
            label: 'Perangkat',
          ),
        ],
      ),
    );
  }

  // ── Emergency Stop Logic ───────────────────────────────────────────────────

  Future<void> _confirmEmergencyStop(String deviceId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.danger, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Hentikan Darurat?',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.danger,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'Motor feeder akan langsung dimatikan dan sistem masuk status DARURAT.\n\n'
          'Fungsi pemberian pakan otomatis & terjadwal akan berhenti '
          'hingga status darurat direset.',
          style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Batal',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hentikan Sekarang'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _sendEmergencyStop(deviceId);
    }
  }

  Future<void> _sendEmergencyStop(String deviceId) async {
    if (_isEmergencyLoading) return;
    setState(() => _isEmergencyLoading = true);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .sendCommand(deviceId, 'EMERGENCY_STOP');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perintah HENTIKAN DARURAT telah dikirim.'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengirim perintah darurat: $e'),
            backgroundColor: AppTheme.warning,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isEmergencyLoading = false);
    }
  }

  Future<void> _sendEmergencyReset(String deviceId) async {
    if (_isEmergencyLoading) return;
    setState(() => _isEmergencyLoading = true);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .sendCommand(deviceId, 'RESET_EMERGENCY');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perintah reset darurat telah dikirim.'),
            backgroundColor: AppTheme.warning,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mereset status darurat: $e'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isEmergencyLoading = false);
    }
  }
}

// =============================================================================
// TOMBOL HENTIKAN DARURAT (APPBAR)
// =============================================================================

class _EmergencyStopButton extends StatelessWidget {
  const _EmergencyStopButton({
    required this.deviceId,
    required this.isLoading,
    required this.onPressed,
  });

  final String deviceId;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Material(
        color: AppTheme.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: isLoading ? null : onPressed,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.danger.withValues(alpha: 0.35),
              ),
            ),
            child: isLoading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.danger,
                    ),
                  )
                : const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 14,
                        color: AppTheme.danger,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'DARURAT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.danger,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// POND SWITCHER DROPDOWN
// =============================================================================

class _PondSwitcherDropdown extends ConsumerWidget {
  final List<AquaDevice> devices;
  final AquaDevice activeDevice;

  const _PondSwitcherDropdown({
    required this.devices,
    required this.activeDevice,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'Pilih Kolam',
      offset: const Offset(0, 46),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.border),
      ),
      color: AppTheme.surface,
      onSelected: (deviceId) async {
        if (deviceId == '__add__') {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const PairDeviceScreen()),
          );
        } else {
          await ref
              .read(selectedDeviceIdProvider.notifier)
              .selectDevice(deviceId);
        }
      },
      itemBuilder: (ctx) => [
        ...devices.map<PopupMenuEntry<String>>(
          (device) => PopupMenuItem<String>(
            value: device.id,
            child: Row(
              children: [
                _OnlineDot(isOnline: device.isOnline),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.pondName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: device.id == activeDevice.id
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        '${device.fishType} · ${device.serialNumber}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (device.id == activeDevice.id)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: AppTheme.primary,
                  ),
              ],
            ),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: '__add__',
          child: Row(
            children: [
              Icon(
                Icons.add_circle_outline_rounded,
                size: 18,
                color: AppTheme.primary,
              ),
              SizedBox(width: 10),
              Text(
                'Tambah Kolam / Alat',
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _OnlineDot(isOnline: activeDevice.isOnline),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    activeDevice.pondName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    activeDevice.fishType,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: AppTheme.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _OnlineDot extends StatelessWidget {
  final bool isOnline;
  const _OnlineDot({required this.isOnline});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: isOnline ? AppTheme.success : const Color(0xFF94A3B8),
        shape: BoxShape.circle,
        boxShadow: isOnline
            ? [
                BoxShadow(
                  color: AppTheme.success.withValues(alpha: 0.45),
                  blurRadius: 5,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
    );
  }
}

// =============================================================================
// BANNER EMERGENCY
// =============================================================================

class _EmergencyBanner extends StatelessWidget {
  final String deviceId;
  final bool isLoading;
  final VoidCallback onReset;

  const _EmergencyBanner({
    required this.deviceId,
    required this.isLoading,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.danger,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.white,
              size: 19,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'STATUS DARURAT AKTIF — Motor dinonaktifkan oleh perangkat.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: isLoading ? null : onReset,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Reset Darurat',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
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
// BANNER OFFLINE
// =============================================================================

class _OfflineBanner extends StatelessWidget {
  final AquaDevice device;
  const _OfflineBanner({required this.device});

  @override
  Widget build(BuildContext context) {
    final hasHeartbeat = device.lastHeartbeatAt != null;
    final lastSeen = AquaFormatters.formatRelativeWib(device.lastHeartbeatAt);
    final message = hasHeartbeat
        ? 'Perangkat Offline — Terakhir terhubung $lastSeen. '
            'Kendali jarak jauh dinonaktifkan.'
        : 'Perangkat belum pernah terhubung — Nyalakan unit Jetson Nano '
            'di kolam. Kendali jarak jauh dinonaktifkan.';

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFFFFFBEB),
        border: Border(
          bottom: BorderSide(color: Color(0xFFFDE68A), width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 1),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(
              Icons.wifi_off_rounded,
              size: 14,
              color: Color(0xFFB45309),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF92400E),
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
