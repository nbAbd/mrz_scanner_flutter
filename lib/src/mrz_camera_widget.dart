import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'mrz_overlay_painter.dart';
import 'mrz_result.dart';
import 'mrz_scanner.dart';
import 'mrz_format.dart';
import 'scan_exception.dart';

/// Full-screen MRZ camera widget with manual capture.
///
/// On success [onResult] fires. On scan failure the error is shown inline
/// and the user stays on the camera page — they can tap Capture to retry
/// or use the back button to leave. [onError] only fires for fatal errors
/// (camera init failure) where the widget cannot recover.
class MrzCameraWidget extends StatefulWidget {
  const MrzCameraWidget({
    super.key,
    required this.onResult,
    this.onError,
    this.format = MrzFormat.td1,
    this.enableTorchButton = true,
    this.enableGalleryButton = true,
    this.hintText,
    this.loadingWidget,
  });

  final ValueChanged<MrzResult> onResult;

  /// Only called for fatal errors (camera not available, init failed).
  /// NOT called for scan/parse failures — those are shown inline.
  final ValueChanged<ScanException>? onError;

  final MrzFormat format;
  final bool enableTorchButton;
  final bool enableGalleryButton;
  final String? hintText;
  final Widget? loadingWidget;

  @override
  State<MrzCameraWidget> createState() => _MrzCameraWidgetState();
}

class _MrzCameraWidgetState extends State<MrzCameraWidget> {
  late final MrzScanner _scanner;

  bool _initialised = false;
  bool _torchOn = false;
  bool _isProcessing = false;

  /// Fatal error (camera init). Shows _ErrorView, widget is not usable.
  String? _fatalError;

  /// Transient scan error. Shown inline, clears on next capture attempt.
  String? _scanError;

  @override
  void initState() {
    super.initState();
    _scanner = MrzScanner(targetFormat: widget.format);
    _initScanner();
  }

  Future<void> _initScanner() async {
    try {
      await _scanner.initialize();
      if (!mounted) return;
      setState(() => _initialised = true);
    } on ScanException catch (e) {
      if (!mounted) return;
      setState(() => _fatalError = e.message);
      widget.onError?.call(e);
    }
  }

  Future<void> _capture() async {
    if (_isProcessing || !_initialised) return;

    setState(() {
      _isProcessing = true;
      _scanError = null;
    });

    try {
      final result = await _scanner.captureAndProcess();
      if (!mounted) return;
      setState(() => _isProcessing = false);
      if (result != null) {
        widget.onResult(result);
      } else {
        setState(() => _scanError = 'Failed to take photo. Try again.');
      }
    } on ScanException catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _scanError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _scanError = 'Something went wrong. Try again.';
      });
    }
  }

  Future<void> _toggleTorch() async {
    if (!_initialised || _isProcessing) return;
    await _scanner.toggleTorch();
    if (!mounted) return;
    setState(() => _torchOn = _scanner.isTorchOn);
  }

  Future<void> _pickFromGallery() async {
    if (_isProcessing || !_initialised) return;

    // Open the picker first — no processing overlay while the user browses.
    final picked = await _scanner.pickGalleryImage();
    if (!mounted || picked == null) return;

    // Image selected — NOW show the processing state.
    setState(() {
      _isProcessing = true;
      _scanError = null;
    });

    try {
      final result = await _scanner.processCapturedImage(picked);
      if (!mounted) return;
      setState(() => _isProcessing = false);
      widget.onResult(result);
    } on ScanException catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _scanError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _scanError = 'Something went wrong. Try again.';
      });
    }
  }

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_fatalError != null) return _ErrorView(message: _fatalError!);

    if (!_initialised) {
      return widget.loadingWidget ??
          const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Camera preview
        _CameraPreviewFill(controller: _scanner.cameraController!),

        // Overlay with document frame
        CustomPaint(
          painter: MrzOverlayPainter(
            format: widget.format,
            animationValue: 0,
            indicatorColor: _scanError != null
                ? const Color(0xFFEF5350)
                : const Color(0xFF00E5FF),
            overlayColor: const Color(0xBB000000),
            strokeWidth: 3.0,
          ),
          size: Size.infinite,
        ),

        // Processing overlay
        if (_isProcessing)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x99000000),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text(
                      'Processing…',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Error or hint text
        Positioned(
          bottom: 130,
          left: 24,
          right: 24,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _scanError != null
                ? _InlineError(
                    key: ValueKey(_scanError),
                    message: _scanError!,
                  )
                : Text(
                    key: const ValueKey('hint'),
                    widget.hintText ??
                        'Align the MRZ zone in the frame, then tap Capture',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      shadows: [
                        Shadow(color: Colors.black54, blurRadius: 4),
                      ],
                    ),
                  ),
          ),
        ),

        // Bottom controls
        Positioned(
          bottom: 40,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (widget.enableTorchButton)
                _CircleButton(
                  icon: _torchOn ? Icons.flashlight_off : Icons.flashlight_on,
                  tooltip: _torchOn ? 'Turn off flash' : 'Turn on flash',
                  onTap: _isProcessing ? null : _toggleTorch,
                )
              else
                const SizedBox(width: 56, height: 56),
              _ShutterButton(
                onPressed: _isProcessing ? null : _capture,
              ),
              if (widget.enableGalleryButton)
                _CircleButton(
                  icon: Icons.photo_library_outlined,
                  tooltip: 'Pick from gallery',
                  onTap: _isProcessing ? null : _pickFromGallery,
                )
              else
                const SizedBox(width: 56, height: 56),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Sub-widgets ─────────────────────────────────────────────────────────────

class _InlineError extends StatelessWidget {
  const _InlineError({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xDD2C1010),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEF5350), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFEF5350), size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraPreviewFill extends StatelessWidget {
  const _CameraPreviewFill({required this.controller});
  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.previewSize!.height,
          height: controller.value.previewSize!.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
            color: Colors.white.withValues(alpha: 0.2),
          ),
          child: Icon(
            Icons.camera_alt,
            size: 36,
            color: onPressed == null ? Colors.white38 : Colors.white,
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.45),
            border: Border.all(color: Colors.white38, width: 1),
          ),
          child: Icon(icon, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
