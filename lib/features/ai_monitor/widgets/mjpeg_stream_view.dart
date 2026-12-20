import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Widget penampil aliran video MJPEG (`multipart/x-mixed-replace`) berbasis Dart murni.
///
/// - Pada Android/iOS/Desktop: membuka koneksi HTTP streaming via `http.Client().send(...)`,
///   memindai batas frame JPEG (`0xFF 0xD8` hingga `0xFF 0xD9`), lalu me-render frame
///   secara mulus menggunakan `Image.memory(..., gaplessPlayback: true)`.
/// - Pada Web / Mobile Preview: menggunakan `Image.network(..., gaplessPlayback: true)`
///   agar kompatibel dengan mesin browser tanpa terhambat buffering Fetch/XHR.
class MjpegStreamView extends StatefulWidget {
  const MjpegStreamView({
    super.key,
    required this.streamUrl,
    this.fit = BoxFit.cover,
    this.connectionTimeout = const Duration(seconds: 8),
    this.frameTimeout = const Duration(seconds: 10),
    this.onStreamConnected,
    this.onStreamError,
    this.loadingBuilder,
    this.errorBuilder,
  });

  final String streamUrl;
  final BoxFit fit;
  final Duration connectionTimeout;
  final Duration frameTimeout;
  final VoidCallback? onStreamConnected;
  final ValueChanged<String>? onStreamError;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(
    BuildContext context,
    String errorMessage,
    VoidCallback retry,
  )?
  errorBuilder;

  @override
  State<MjpegStreamView> createState() => _MjpegStreamViewState();
}

class _MjpegStreamViewState extends State<MjpegStreamView> {
  static const int _maxFrameBytes = 2 * 1024 * 1024; // Batas aman 2 MB / frame

  http.Client? _client;
  StreamSubscription<List<int>>? _subscription;
  Timer? _stallTimer;

  Uint8List? _currentFrame;
  bool _isLoading = true;
  String? _errorMessage;

  int _runGeneration = 0;
  bool _disposed = false;
  bool _connectedNotified = false;
  bool _webErrorNotified = false;
  int _webReloadKey = 0;

  // Buffer & state pemindai JPEG (SOI: 0xFF 0xD8 -> EOI: 0xFF 0xD9)
  final List<int> _frameBuffer = <int>[];
  bool _collectingFrame = false;
  int _prevByte = -1;

  @override
  void initState() {
    super.initState();
    _startStream();
  }

  @override
  void didUpdateWidget(covariant MjpegStreamView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamUrl.trim() != widget.streamUrl.trim()) {
      _startStream();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _teardownStream();
    super.dispose();
  }

  void retry() {
    if (_disposed) return;
    _startStream();
  }

  bool _isCurrentRun(int runId) => !_disposed && mounted && _runGeneration == runId;

  void _notifyConnected() {
    if (_connectedNotified) return;
    _connectedNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && mounted) {
        widget.onStreamConnected?.call();
      }
    });
  }

  void _notifyError(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && mounted) {
        widget.onStreamError?.call(message);
      }
    });
  }

  void _teardownStream() {
    _runGeneration++;
    _stallTimer?.cancel();
    _stallTimer = null;
    _subscription?.cancel();
    _subscription = null;
    try {
      _client?.close();
    } catch (_) {
      // Abaikan error penutupan socket
    }
    _client = null;
    _frameBuffer.clear();
    _collectingFrame = false;
    _prevByte = -1;
  }

  Future<void> _startStream() async {
    _teardownStream();
    final int runId = _runGeneration;

    _connectedNotified = false;
    _webErrorNotified = false;

    final rawUrl = widget.streamUrl.trim();
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      final msg =
          'Protokol stream tidak didukung untuk pemutar langsung ($rawUrl).';
      setState(() {
        _isLoading = false;
        _currentFrame = null;
        _errorMessage = msg;
      });
      _notifyError(msg);
      return;
    }

    if (kIsWeb) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _webReloadKey++;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final client = http.Client();
    _client = client;

    try {
      final request = http.Request('GET', uri);
      request.headers['Accept'] = 'multipart/x-mixed-replace, image/jpeg, */*';
      request.headers['Cache-Control'] = 'no-cache';
      request.headers['Connection'] = 'keep-alive';

      final streamedResponse = await client
          .send(request)
          .timeout(widget.connectionTimeout);

      if (!_isCurrentRun(runId)) return;

      if (streamedResponse.statusCode < 200 ||
          streamedResponse.statusCode >= 300) {
        _handleFailure(
          'Server kamera merespons HTTP ${streamedResponse.statusCode}.',
          runId,
        );
        return;
      }

      _resetStallTimer(runId);

      _subscription = streamedResponse.stream.listen(
        (chunk) => _processChunk(chunk, runId),
        onError: (Object err) {
          _handleFailure('Koneksi video terputus ($err).', runId);
        },
        onDone: () {
          _handleFailure('Siaran video dari unit kamera dihentikan.', runId);
        },
        cancelOnError: true,
      );
    } on TimeoutException {
      _handleFailure(
        'Koneksi ke server video timeout (${widget.connectionTimeout.inSeconds} detik).',
        runId,
      );
    } catch (err) {
      _handleFailure('Gagal terhubung ke server live video.', runId);
    }
  }

  void _resetStallTimer(int runId) {
    _stallTimer?.cancel();
    _stallTimer = Timer(widget.frameTimeout, () {
      _handleFailure(
        'Aliran frame video terhenti (timeout ${widget.frameTimeout.inSeconds} detik).',
        runId,
      );
    });
  }

  void _processChunk(List<int> chunk, int runId) {
    if (!_isCurrentRun(runId)) return;

    for (var i = 0; i < chunk.length; i++) {
      final byte = chunk[i];
      if (!_collectingFrame) {
        if (_prevByte == 0xFF && byte == 0xD8) {
          _frameBuffer
            ..clear()
            ..add(0xFF)
            ..add(0xD8);
          _collectingFrame = true;
          _prevByte = -1;
          continue;
        }
      } else {
        _frameBuffer.add(byte);
        if (_frameBuffer.length > _maxFrameBytes) {
          _frameBuffer.clear();
          _collectingFrame = false;
          _prevByte = -1;
          continue;
        }
        if (_prevByte == 0xFF && byte == 0xD9) {
          final frameBytes = Uint8List.fromList(_frameBuffer);
          _frameBuffer.clear();
          _collectingFrame = false;
          _prevByte = -1;
          _onFrameReady(frameBytes, runId);
          continue;
        }
      }
      _prevByte = byte;
    }
  }

  void _onFrameReady(Uint8List frameBytes, int runId) {
    if (!_isCurrentRun(runId)) return;

    _resetStallTimer(runId);
    _notifyConnected();

    setState(() {
      _currentFrame = frameBytes;
      _isLoading = false;
      _errorMessage = null;
    });
  }

  void _handleFailure(String message, int runId) {
    if (!_isCurrentRun(runId)) return;

    _teardownStream();
    setState(() {
      _isLoading = false;
      _errorMessage = message;
    });
    _notifyError(message);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return _buildWebView(context);
    }

    if (_errorMessage != null) {
      if (widget.errorBuilder != null) {
        return widget.errorBuilder!(context, _errorMessage!, retry);
      }
      return _DefaultStreamErrorView(message: _errorMessage!, onRetry: retry);
    }

    final frame = _currentFrame;
    if (frame != null) {
      return Image.memory(
        frame,
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }

    if (_isLoading) {
      return widget.loadingBuilder?.call(context) ??
          const _DefaultStreamLoadingView();
    }

    return const _DefaultStreamLoadingView();
  }

  Widget _buildWebView(BuildContext context) {
    final trimmed = widget.streamUrl.trim();
    final separator = trimmed.contains('?') ? '&' : '?';
    final cacheBustedUrl = '$trimmed${separator}v=$_webReloadKey';

    return Image.network(
      cacheBustedUrl,
      key: ValueKey('web_mjpeg_${widget.streamUrl}_$_webReloadKey'),
      fit: widget.fit,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if ((wasSynchronouslyLoaded || frame != null) && !_connectedNotified) {
          _connectedNotified = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_disposed) {
              widget.onStreamConnected?.call();
            }
          });
        }
        if (wasSynchronouslyLoaded || frame != null) {
          return child;
        }
        return widget.loadingBuilder?.call(context) ??
            const _DefaultStreamLoadingView();
      },
      errorBuilder: (context, error, stackTrace) {
        const msg = 'Tidak dapat terhubung ke stream kamera dari browser.';
        if (!_webErrorNotified) {
          _webErrorNotified = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_disposed) {
              widget.onStreamError?.call(msg);
            }
          });
        }
        if (widget.errorBuilder != null) {
          return widget.errorBuilder!(context, msg, retry);
        }
        return _DefaultStreamErrorView(message: msg, onRetry: retry);
      },
    );
  }
}

class _DefaultStreamLoadingView extends StatelessWidget {
  const _DefaultStreamLoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2.2),
          SizedBox(height: 10),
          Text(
            'Menghubungkan ke Live Video...',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}

class _DefaultStreamErrorView extends StatelessWidget {
  const _DefaultStreamErrorView({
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
              size: 34,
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
            const SizedBox(height: 14),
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
