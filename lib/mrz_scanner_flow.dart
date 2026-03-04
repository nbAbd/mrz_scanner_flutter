import 'package:flutter/material.dart';
import 'package:mrz_scanner_flutter/src/mrz_camera_widget.dart';
import 'package:mrz_scanner_flutter/src/mrz_format.dart';
import 'package:mrz_scanner_flutter/src/mrz_result.dart';
import 'package:mrz_scanner_flutter/src/mrz_result_display_widget.dart';
import 'package:mrz_scanner_flutter/src/scan_exception.dart';

/// Drop-in scan flow for module integration: Camera → Result (Retry / Confirm).
///
/// Use in another project:
/// ```dart
/// Navigator.push(
///   context,
///   MaterialPageRoute(
///     builder: (_) => MrzScannerFlow(
///       format: MrzFormat.td1,
///       onConfirm: (result) {
///         Navigator.pop(context, result);
///       },
///     ),
///   ),
/// );
/// ```
class MrzScannerFlow extends StatelessWidget {
  const MrzScannerFlow({
    super.key,
    required this.onConfirm,
    this.format = MrzFormat.td1,
    this.onError,
    this.hintText,
  });

  final ValueChanged<MrzResult> onConfirm;
  final MrzFormat format;
  final ValueChanged<ScanException>? onError;
  final String? hintText;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00E5FF),
          brightness: Brightness.dark,
        ),
      ),
      home: _ScannerPage(
        format: format,
        hintText: hintText,
        onResult: (result) => _openResult(context, result),
        onError: onError,
      ),
    );
  }

  void _openResult(BuildContext context, MrzResult result) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _ResultPage(
          result: result,
          onRetry: () => Navigator.pop(context),
          onConfirm: () {
            onConfirm(result);
            // Host is expected to pop the route (e.g. Navigator.pop(context, result)).
          },
        ),
      ),
    );
  }
}

class _ScannerPage extends StatelessWidget {
  const _ScannerPage({
    required this.format,
    required this.onResult,
    this.hintText,
    this.onError,
  });

  final MrzFormat format;
  final ValueChanged<MrzResult> onResult;
  final String? hintText;
  final ValueChanged<ScanException>? onError;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(format.label),
      ),
      body: MrzCameraWidget(
        format: format,
        hintText:
            hintText ?? 'Align the MRZ zone in the frame, then tap Capture',
        enableTorchButton: true,
        enableGalleryButton: true,
        onResult: onResult,
        onError: onError,
      ),
    );
  }
}

class _ResultPage extends StatelessWidget {
  const _ResultPage({
    required this.result,
    required this.onRetry,
    required this.onConfirm,
  });

  final MrzResult result;
  final VoidCallback onRetry;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Result')),
      body: SingleChildScrollView(
        child: MrzResultDisplayWidget(
          result: result,
          onScanAgain: onRetry,
          onConfirm: onConfirm,
        ),
      ),
    );
  }
}
