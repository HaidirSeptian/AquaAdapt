import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/aqua_formatters.dart';
import '../../core/utils/supabase_error_mapper.dart';
import '../../core/widgets/aqua_ui.dart';
import '../../models/aqua_device.dart';
import '../../models/device_command.dart';
import '../../models/terminal_log.dart';
import '../../providers/aqua_providers.dart';
import 'widgets/mjpeg_stream_view.dart';

// =============================================================================
// AI MONITOR SCREEN — Halaman Monitor AI
// =============================================================================

class AiMonitorScreen extends ConsumerStatefulWidget {
  const AiMonitorScreen({super.key, required this.device});

  final AquaDevice device;

  @override
  ConsumerState<AiMonitorScreen> createState() => _AiMonitorScreenState();
}

class _AiMonitorScreenState extends ConsumerState<AiMonitorScreen> {
  /// Pilihan eksplisit pengguna untuk memakai mode Hemat Kuota (Snapshot Cloud).
  /// Default `false` agar mode Live Video aktif otomatis saat perangkat ONLINE & URL tersedia.
  bool _manualSnapshotMode = false;
  bool _streamFailed = false;
  String? _streamError;
  int _streamReloadSeq = 0;

  @override
  void didUpdateWidget(covariant AiMonitorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final urlChanged =
        oldWidget.device.id != widget.device.id ||
        oldWidget.device.streamUrl.trim() != widget.device.streamUrl.trim();
    final cameOnline = !oldWidget.device.isOnline && widget.device.isOnline;
    if (urlChanged || cameOnline) {
      _streamFailed = false;
      _streamError = null;
      _streamReloadSeq++;
    }
  }

  void _toggleMode() {
    setState(() {
      _manualSnapshotMode = !_manualSnapshotMode;
      if (!_manualSnapshotMode) {
        _streamFailed = false;
        _streamError = null;
        _streamReloadSeq++;
      }
    });
  }

  void _retryStream() {
    setState(() {
      _manualSnapshotMode = false;
      _streamFailed = false;
      _streamError = null;
      _streamReloadSeq++;
    });
  }

  void _handleStreamConnected() {
    if (!mounted) return;
    if (_streamFailed || _streamError != null) {
      setState(() {
        _streamFailed = false;
        _streamError = null;
      });
    }
  }

  void _handleStreamError(String message) {
    if (!mounted) return;
    setState(() {
      _streamFailed = true;
      _streamError = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final terminalAsync = ref.watch(terminalLogsProvider(device.id));
    final latestCmd = ref.watch(latestDeviceCommandProvider(device.id));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(deviceCommandsProvider(device.id));
        ref.invalidate(terminalLogsProvider(device.id));
      },
      color: AppTheme.primary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // ── HUD Header ───────────────────────────────────────────────────
          _HudHeader(device: device),
          const SizedBox(height: 14),

          // ── Viewport Kamera ───────────────────────────────────────────────
          _CameraViewport(
            device: device,
            manualSnapshotMode: _manualSnapshotMode,
            streamFailed: _streamFailed,
            streamError: _streamError,
            streamReloadSeq: _streamReloadSeq,
            onToggleMode: _toggleMode,
            onRetryStream: _retryStream,
            onStreamConnected: _handleStreamConnected,
            onStreamError: _handleStreamError,
          ),
          const SizedBox(height: 14),

          // ── Overlay Badge Metrik AI ───────────────────────────────────────
          _AiBadgeRow(device: device),
          const SizedBox(height: 14),

          // ── Pelacak Status Perintah Terakhir ─────────────────────────────
          if (latestCmd != null) ...[
            _LastCommandTracker(command: latestCmd),
            const SizedBox(height: 14),
          ],

          // ── Panel Kendali Jarak Jauh ──────────────────────────────────────
          _RemoteControlPanel(device: device),
          const SizedBox(height: 14),

          // ── Grid Metrik Real-Time ─────────────────────────────────────────
          _MetricsGrid(device: device),
          const SizedBox(height: 14),

          // ── Riwayat Kejadian Terbaru (Terminal Logs) ──────────────────────
          terminalAsync.when(
            data: (logs) => _TerminalLogCard(logs: logs.take(8).toList()),
            loading: () =>
                const _SectionCard(child: _LoadingRow(label: 'Memuat log...')),
            error: (_, _) => const _SectionCard(
              child: _LoadingRow(label: 'Gagal memuat log terminal.'),
            ),
          ),

          // Spacer bawah supaya konten tidak tertutup bottom nav
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// =============================================================================
// HUD HEADER
// =============================================================================

class _HudHeader extends StatelessWidget {
  const _HudHeader({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                device.pondName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              Text(
                device.serialNumber,
                style: AppTheme.mono(fontSize: 11, color: AppTheme.textMuted),
              ),
            ],
          ),
        ),
        // Badge ONLINE / OFFLINE
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: device.isOnline
                ? AppTheme.success.withValues(alpha: 0.12)
                : AppTheme.textMuted.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: device.isOnline
                  ? AppTheme.success.withValues(alpha: 0.4)
                  : AppTheme.textMuted.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: device.isOnline
                      ? AppTheme.success
                      : AppTheme.textMuted,
                  shape: BoxShape.circle,
                  boxShadow: device.isOnline
                      ? [
                          BoxShadow(
                            color: AppTheme.success.withValues(alpha: 0.5),
                            blurRadius: 4,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                device.isOnline ? 'ONLINE' : 'OFFLINE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: device.isOnline
                      ? AppTheme.success
                      : AppTheme.textMuted,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// VIEWPORT KAMERA KOLAM
// =============================================================================

class _CameraViewport extends StatelessWidget {
  const _CameraViewport({
    required this.device,
    required this.manualSnapshotMode,
    required this.streamFailed,
    required this.streamError,
    required this.streamReloadSeq,
    required this.onToggleMode,
    required this.onRetryStream,
    required this.onStreamConnected,
    required this.onStreamError,
  });

  final AquaDevice device;
  final bool manualSnapshotMode;
  final bool streamFailed;
  final String? streamError;
  final int streamReloadSeq;
  final VoidCallback onToggleMode;
  final VoidCallback onRetryStream;
  final VoidCallback onStreamConnected;
  final ValueChanged<String> onStreamError;

  @override
  Widget build(BuildContext context) {
    final hasSnapshot = device.hasSnapshot;
    final hasStream = device.hasStreamUrl;
    final canUseLiveStream = hasStream && device.isOnline;
    final isLiveActive = canUseLiveStream && !manualSnapshotMode && !streamFailed;
    final isStreamFallback =
        canUseLiveStream && !manualSnapshotMode && streamFailed;
    final showZoomHint = !isLiveActive && hasSnapshot && !isStreamFallback;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Bagian Visual
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Konten utama: Live Video MJPEG -> Fallback Snapshot Cloud -> Empty State
                if (isLiveActive)
                  MjpegStreamView(
                    key: ValueKey(
                      'mjpeg_${device.id}_${device.streamUrl}_$streamReloadSeq',
                    ),
                    streamUrl: device.streamUrl,
                    fit: BoxFit.cover,
                    onStreamConnected: onStreamConnected,
                    onStreamError: onStreamError,
                  )
                else if (isStreamFallback && hasSnapshot)
                  _SnapshotView(device: device)
                else if (isStreamFallback && !hasSnapshot)
                  _StreamDisconnectedView(
                    message:
                        streamError ??
                        'Koneksi Live Video terputus atau timeout.',
                    onRetry: onRetryStream,
                  )
                else if (hasSnapshot)
                  _SnapshotView(device: device)
                else
                  _EmptyVisualState(),

                // Badge status kiri atas (LIVE / Fallback Snapshot)
                if (isLiveActive)
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppTheme.danger.withValues(alpha: 0.7),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fiber_manual_record_rounded,
                            size: 10,
                            color: Color(0xFFEF4444),
                          ),
                          SizedBox(width: 5),
                          Text(
                            'LIVE VIDEO',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (isStreamFallback && hasSnapshot)
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppTheme.warning.withValues(alpha: 0.7),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cloud_download_rounded,
                            size: 11,
                            color: AppTheme.warning,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Fallback Snapshot Cloud',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Kanan atas: tombol Muat Ulang Video saat fallback atau hint Perbesar
                if (isStreamFallback && hasSnapshot)
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onRetryStream,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.refresh_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Muat Ulang Video',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else if (showZoomHint)
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.zoom_out_map_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Perbesar',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Overlay feed density di pojok kanan bawah
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: _OverlayBadge(
                    label: 'KEPADATAN',
                    value: '${device.feedDensityPct}%',
                    color: _densityColor(device.feedDensityPct),
                  ),
                ),

                // Overlay kondisi ikan di pojok kiri bawah
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: _OverlayBadge(
                    label: 'KONDISI',
                    value: device.fishCondition,
                    color: _conditionColor(device.fishCondition),
                  ),
                ),
              ],
            ),
          ),

          // Footer toolbar: status koneksi + saklar cepat Live Video <-> Hemat Kuota
          if (hasSnapshot || hasStream)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        isLiveActive
                            ? Icons.videocam_rounded
                            : isStreamFallback
                            ? Icons.wifi_off_rounded
                            : Icons.schedule_rounded,
                        size: 13,
                        color: isLiveActive
                            ? const Color(0xFF38BDF8)
                            : isStreamFallback
                            ? AppTheme.warning
                            : Colors.white54,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isLiveActive
                              ? 'Live Video aktif (${device.streamUrl})'
                              : isStreamFallback
                              ? 'Stream terputus / timeout — menampilkan Snapshot Cloud'
                              : canUseLiveStream && manualSnapshotMode
                              ? 'Mode Hemat Kuota • ${AquaFormatters.formatFullTimeWib(device.snapshotUpdatedAt ?? device.updatedAt)}'
                              : hasStream && !device.isOnline
                              ? 'Perangkat OFFLINE — menampilkan Snapshot Cloud'
                              : 'Diperbarui: ${AquaFormatters.formatFullTimeWib(device.snapshotUpdatedAt ?? device.updatedAt)}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: Colors.white70,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (canUseLiveStream) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: [
                        if (isStreamFallback)
                          _ViewportActionChip(
                            icon: Icons.refresh_rounded,
                            label: 'Muat Ulang Video',
                            accentColor: AppTheme.warning,
                            onTap: onRetryStream,
                          ),
                        _ViewportActionChip(
                          icon: isLiveActive || isStreamFallback
                              ? Icons.data_saver_on_rounded
                              : Icons.videocam_rounded,
                          label: isLiveActive || isStreamFallback
                              ? 'Hemat Kuota (Snapshot)'
                              : 'Buka Live Video',
                          accentColor: AppTheme.primary,
                          onTap: onToggleMode,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Color _densityColor(int pct) {
    if (pct >= 70) return AppTheme.success;
    if (pct >= 40) return AppTheme.warning;
    return AppTheme.danger;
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

// ── Snapshot View ─────────────────────────────────────────────────────────────

class _SnapshotView extends StatelessWidget {
  const _SnapshotView({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _openFullscreen(context),
      child: CachedNetworkImage(
        // Gunakan key berbasis snapshotUpdatedAt agar CachedNetworkImage
        // meng-cache-bust saat gambar baru tersedia dari Jetson Nano.
        key: ValueKey(device.snapshotUpdatedAt?.millisecondsSinceEpoch ?? 0),
        imageUrl: device.latestSnapshotUrl,
        fit: BoxFit.cover,
        placeholder: (_, _) => const Center(
          child: CircularProgressIndicator(
            color: AppTheme.primary,
            strokeWidth: 2,
          ),
        ),
        errorWidget: (_, url, _) => _ImageError(url: url),
      ),
    );
  }

  void _openFullscreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullscreenSnapshot(
          url: device.latestSnapshotUrl,
          pondName: device.pondName,
          snapshotAt: device.snapshotUpdatedAt ?? device.updatedAt,
        ),
      ),
    );
  }
}

// ── Stream Disconnected & Toolbar Chip ────────────────────────────────────────

class _StreamDisconnectedView extends StatelessWidget {
  const _StreamDisconnectedView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_rounded,
              size: 36,
              color: AppTheme.warning,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white70,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Muat Ulang Video'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewportActionChip extends StatelessWidget {
  const _ViewportActionChip({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: accentColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: accentColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Empty Visual State ────────────────────────────────────────────────────────

class _EmptyVisualState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              size: 44,
              color: Colors.white.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 12),
            const Text(
              'Belum ada citra dari kamera kolam.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Citra otomatis muncul saat perangkat\nJetson Nano aktif memantau.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white54,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Image Error ───────────────────────────────────────────────────────────────

class _ImageError extends StatelessWidget {
  const _ImageError({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.broken_image_outlined,
            size: 28,
            color: AppTheme.danger,
          ),
          const SizedBox(height: 8),
          const Text(
            'Gagal memuat gambar dari Supabase Storage.',
            style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ── Fullscreen Snapshot ───────────────────────────────────────────────────────

class _FullscreenSnapshot extends StatelessWidget {
  const _FullscreenSnapshot({
    required this.url,
    required this.pondName,
    required this.snapshotAt,
  });

  final String url;
  final String pondName;
  final DateTime snapshotAt;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              pondName,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Text(
              AquaFormatters.formatFullTimeWib(snapshotAt),
              style: const TextStyle(fontSize: 11, color: Colors.white60),
            ),
          ],
        ),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 6.0,
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.contain,
            placeholder: (_, _) =>
                const CircularProgressIndicator(color: AppTheme.primary),
            errorWidget: (_, _, _) => const Icon(
              Icons.broken_image_outlined,
              size: 48,
              color: AppTheme.danger,
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// OVERLAY BADGE AI
// =============================================================================

class _OverlayBadge extends StatelessWidget {
  const _OverlayBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 8,
              color: Colors.white60,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// ROW BADGE AI (di bawah viewport)
// =============================================================================

class _AiBadgeRow extends StatelessWidget {
  const _AiBadgeRow({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MetaBadge(
            label: 'POOL STATUS',
            value: device.poolStatus,
            color: AppTheme.primary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetaBadge(
            label: 'CONFIDENCE',
            value: '${(device.aiConfidence * 100).toStringAsFixed(1)}%',
            color: _confidenceColor(device.aiConfidence),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetaBadge(
            label: 'FEEDER',
            value: device.feederStatus,
            color: device.isEmergencyStop
                ? AppTheme.danger
                : device.isOnline
                ? AppTheme.success
                : AppTheme.textMuted,
          ),
        ),
      ],
    );
  }

  Color _confidenceColor(double c) {
    if (c >= 0.75) return AppTheme.success;
    if (c >= 0.50) return AppTheme.warning;
    return AppTheme.danger;
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTheme.mono(
              fontSize: 10,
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
// PELACAK STATUS PERINTAH TERAKHIR
// =============================================================================

class _LastCommandTracker extends StatelessWidget {
  const _LastCommandTracker({required this.command});
  final DeviceCommand command;

  @override
  Widget build(BuildContext context) {
    final statusColor = command.isPending
        ? AppTheme.warning
        : command.isExecuted
        ? AppTheme.success
        : AppTheme.danger;

    final statusLabel = command.isPending
        ? 'PENDING'
        : command.isExecuted
        ? 'EXECUTED'
        : 'FAILED';

    final statusHint = command.isPending
        ? 'Menunggu Jetson Nano...'
        : command.isExecuted
        ? 'Berhasil dijalankan ${command.executedAt != null ? AquaFormatters.formatTimeWib(command.executedAt!) : ""}'
        : 'Gagal / Kadaluarsa';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          // Animated dot untuk PENDING
          command.isPending
              ? _PulsingDot(color: statusColor)
              : Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _commandLabel(command.command),
                  style: AppTheme.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                Text(
                  statusHint,
                  style: TextStyle(fontSize: 11, color: statusColor),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: statusColor,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _commandLabel(String cmd) {
    switch (cmd) {
      case 'START_AI_CYCLE':
        return 'Mulai Siklus AI';
      case 'MANUAL_FEED':
        return 'Lontar Pakan Manual';
      case 'EMERGENCY_STOP':
        return 'Hentikan Darurat';
      case 'RESET_EMERGENCY':
        return 'Reset Status Darurat';
      case 'CALIBRATE_MOTOR':
        return 'Kalibrasi Motor';
      case 'SYNC_SCHEDULES':
        return 'Sinkronisasi Jadwal';
      default:
        return cmd;
    }
  }
}

// Pulsing dot animasi sederhana untuk PENDING
class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});
  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0.3,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, _) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: _anim.value),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: _anim.value * 0.5),
              blurRadius: 6,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// PANEL KENDALI JARAK JAUH
// =============================================================================

class _RemoteControlPanel extends ConsumerStatefulWidget {
  const _RemoteControlPanel({required this.device});
  final AquaDevice device;

  @override
  ConsumerState<_RemoteControlPanel> createState() =>
      _RemoteControlPanelState();
}

class _RemoteControlPanelState extends ConsumerState<_RemoteControlPanel> {
  bool _isAiToggling = false;
  bool _isCycleLoading = false;
  bool _isManualFeedLoading = false;
  bool _isEmergencyLoading = false;

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final isOffline = !device.isOnline;

    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeader(icon: Icons.tune_rounded, title: 'KENDALI JARAK JAUH'),
          const SizedBox(height: 14),

          // ── Toggle Deteksi AI ──────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.psychology_rounded,
                  size: 18,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Deteksi AI Otomatis',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        'Aktifkan siklus pemantauan & deteksi kelaparan',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _isAiToggling
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppTheme.primary,
                        ),
                      )
                    : Switch(
                        value: device.aiDetectionEnabled,
                        activeThumbColor: AppTheme.primary,
                        onChanged: (val) => _toggleAi(val),
                      ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Pesan Offline ──────────────────────────────────────────────
          if (isOffline)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: AppTheme.textMuted.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.textMuted.withValues(alpha: 0.2),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.wifi_off_rounded,
                    size: 15,
                    color: AppTheme.textMuted,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Perangkat sedang offline — kendali dinonaktifkan.',
                      style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                  ),
                ],
              ),
            ),

          // ── Tombol Aksi 2 Kolom ────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  label: 'Mulai Siklus AI',
                  icon: Icons.play_circle_filled_rounded,
                  color: AppTheme.primary,
                  isLoading: _isCycleLoading,
                  isDisabled: isOffline || _isEmergencyLoading,
                  onPressed: () => _sendStartAiCycle(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionButton(
                  label: 'Lontar Pakan Manual',
                  icon: Icons.grain_rounded,
                  color: AppTheme.success,
                  isLoading: _isManualFeedLoading,
                  isDisabled: isOffline || _isEmergencyLoading,
                  onPressed: () => _confirmManualFeed(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Tombol Hentikan Darurat ────────────────────────────────────
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.danger,
                side: BorderSide(
                  color: device.isEmergencyStop
                      ? AppTheme.danger
                      : AppTheme.danger.withValues(alpha: 0.6),
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                backgroundColor: device.isEmergencyStop
                    ? AppTheme.danger.withValues(alpha: 0.08)
                    : null,
              ),
              onPressed: _isEmergencyLoading
                  ? null
                  : device.isEmergencyStop
                  ? () => _sendCommand('RESET_EMERGENCY')
                  : () => _confirmEmergencyStop(),
              icon: _isEmergencyLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.danger,
                      ),
                    )
                  : Icon(
                      device.isEmergencyStop
                          ? Icons.check_circle_rounded
                          : Icons.warning_amber_rounded,
                      size: 18,
                    ),
              label: Text(
                device.isEmergencyStop
                    ? 'Reset Status Darurat'
                    : 'Hentikan Darurat',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Aksi ──────────────────────────────────────────────────────────────────

  Future<void> _toggleAi(bool enabled) async {
    if (_isAiToggling) return;
    setState(() => _isAiToggling = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .updateDeviceConfig(widget.device.id, aiDetectionEnabled: enabled);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            enabled ? 'Deteksi AI diaktifkan.' : 'Deteksi AI dinonaktifkan.',
          ),
          backgroundColor: enabled ? AppTheme.success : AppTheme.textSecondary,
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
      if (mounted) setState(() => _isAiToggling = false);
    }
  }

  Future<void> _sendStartAiCycle() async {
    if (_isCycleLoading) return;
    setState(() => _isCycleLoading = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .sendCommand(widget.device.id, 'START_AI_CYCLE');
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Siklus AI dimulai — menunggu Jetson Nano.'),
          backgroundColor: AppTheme.primary,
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
      if (mounted) setState(() => _isCycleLoading = false);
    }
  }

  Future<void> _confirmManualFeed() async {
    final device = widget.device;
    final estGrams = device.estimatedGramsPerDispense.round();
    final durSec = device.dispenseDurationSec;
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Lontar Pakan Manual',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Detail lontar berdasarkan kalibrasi perangkat:',
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            _InfoRow(label: 'Durasi Motor', value: '$durSec detik'),
            _InfoRow(
              label: 'Estimasi Pakan',
              value: AquaFormatters.formatWeightGrams(estGrams),
            ),
            _InfoRow(
              label: 'Sisa Stok',
              value: AquaFormatters.formatWeightGrams(
                device.hopperRemainingGrams,
              ),
            ),
          ],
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lontar Sekarang'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isManualFeedLoading = true);
      try {
        await ref.read(deviceRepositoryProvider).sendCommand(
          widget.device.id,
          'MANUAL_FEED',
          <String, dynamic>{'duration_sec': durSec},
        );
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Perintah lontar manual dikirim (~${AquaFormatters.formatWeightGrams(estGrams)}).',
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
        if (mounted) setState(() => _isManualFeedLoading = false);
      }
    }
  }

  Future<void> _confirmEmergencyStop() async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.danger, size: 20),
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
          'Motor feeder akan langsung dimatikan dan sistem masuk status DARURAT. '
          'Semua jadwal otomatis berhenti hingga status direset.',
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
      await _sendCommand('EMERGENCY_STOP', messenger: messenger);
    }
  }

  Future<void> _sendCommand(
    String command, {
    ScaffoldMessengerState? messenger,
  }) async {
    if (_isEmergencyLoading) return;
    setState(() => _isEmergencyLoading = true);
    final msg = messenger ?? ScaffoldMessenger.of(context);
    try {
      await ref
          .read(deviceRepositoryProvider)
          .sendCommand(widget.device.id, command);
      msg.showSnackBar(
        SnackBar(
          content: Text(
            command == 'EMERGENCY_STOP'
                ? 'Perintah HENTIKAN DARURAT dikirim.'
                : 'Perintah reset darurat dikirim.',
          ),
          backgroundColor: command == 'EMERGENCY_STOP'
              ? AppTheme.danger
              : AppTheme.warning,
        ),
      );
    } catch (e) {
      msg.showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.toUserMessage(e)),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isEmergencyLoading = false);
    }
  }
}

// =============================================================================
// GRID METRIK REAL-TIME
// =============================================================================

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.device});
  final AquaDevice device;

  @override
  Widget build(BuildContext context) {
    final estGrams = device.estimatedGramsPerDispense;
    final hopperPct = (device.hopperPercentage * 100).round();
    final hopperKg = device.hopperRemainingGrams / 1000.0;

    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeader(
            icon: Icons.analytics_rounded,
            title: 'METRIK REAL-TIME',
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.5,
            children: [
              _GridMetric(
                label: 'Status Kolam',
                value: device.poolStatus,
                color: AppTheme.primary,
              ),
              _GridMetric(
                label: 'Kepadatan Sebaran',
                value: '${device.feedDensityPct}%',
                color: device.feedDensityPct >= 60
                    ? AppTheme.success
                    : AppTheme.warning,
              ),
              _GridMetric(
                label: 'Est. per Lontar',
                value: AquaFormatters.formatWeightGrams(estGrams),
                color: AppTheme.textPrimary,
              ),
              _GridMetric(
                label: 'Sisa Pakan Ember',
                value: '$hopperPct% (${hopperKg.toStringAsFixed(2)} kg)',
                color: hopperPct <= 15
                    ? AppTheme.danger
                    : hopperPct <= 30
                    ? AppTheme.warning
                    : AppTheme.success,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GridMetric extends StatelessWidget {
  const _GridMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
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
// RIWAYAT KEJADIAN — TERMINAL LOGS
// =============================================================================

class _TerminalLogCard extends StatelessWidget {
  const _TerminalLogCard({required this.logs});
  final List<TerminalLog> logs;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeader(
            icon: Icons.terminal_rounded,
            title: 'RIWAYAT KEJADIAN TERBARU',
            trailing: Text(
              '${logs.length} entri',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'Belum ada log kejadian dari perangkat ini.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.textMuted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            )
          else
            ...logs.map((log) => _TerminalLogRow(log: log)),
        ],
      ),
    );
  }
}

class _TerminalLogRow extends StatelessWidget {
  const _TerminalLogRow({required this.log});
  final TerminalLog log;

  @override
  Widget build(BuildContext context) {
    final color = _levelColor(log.level);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 3),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Text(
              _levelShort(log.level),
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w700,
                color: color,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.message,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textPrimary,
                    height: 1.4,
                  ),
                ),
                Text(
                  AquaFormatters.formatFullTimeWib(log.createdAt),
                  style: AppTheme.mono(fontSize: 10, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _levelColor(String level) {
    switch (level) {
      case 'DARURAT':
        return AppTheme.danger;
      case 'PERINGATAN':
        return AppTheme.warning;
      default:
        return AppTheme.primary;
    }
  }

  String _levelShort(String level) {
    switch (level) {
      case 'DARURAT':
        return 'ERR';
      case 'PERINGATAN':
        return 'WRN';
      default:
        return 'INF';
    }
  }
}

// =============================================================================
// SHARED WIDGETS
// =============================================================================

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AquaCard(child: child);
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.icon, required this.title, this.trailing});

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

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.isLoading,
    required this.isDisabled,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool isLoading;
  final bool isDisabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: isDisabled ? AppTheme.border : color,
          foregroundColor: isDisabled ? AppTheme.textMuted : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: (isLoading || isDisabled) ? null : onPressed,
        icon: isLoading
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDisabled ? AppTheme.textMuted : Colors.white,
                ),
              )
            : Icon(icon, size: 16),
        label: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: AppTheme.mono(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingRow extends StatelessWidget {
  const _LoadingRow({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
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
    );
  }
}
