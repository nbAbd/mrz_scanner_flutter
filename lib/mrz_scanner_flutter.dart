/// mrz_scanner_flutter
///
/// A production-grade Flutter library for scanning and parsing
/// Machine Readable Zones (MRZ) from identity documents.
///
/// Supports:
///   - TD1 : 3 lines × 30 chars  (ID cards, e.g. Kyrgyzstan, Belgian eID)
///   - TD2 : 2 lines × 36 chars  (official travel documents)
///   - TD3 : 2 lines × 44 chars  (passports)
///
/// Usage:
/// ```dart
/// import 'package:mrz_scanner_flutter/mrz_scanner_flutter.dart';
/// ```
library mrz_scanner_flutter;

// ── Models ────────────────────────────────────────────────────────────────────
export 'src/mrz_result.dart';
export 'src/mrz_format.dart';
export 'src/scan_exception.dart';

// ── Parser ────────────────────────────────────────────────────────────────────
export 'src/mrz_parser.dart';
export 'src/mrz_validator.dart';

// ── Scanner ───────────────────────────────────────────────────────────────────
export 'src/mrz_scanner.dart';

// ── Widgets ───────────────────────────────────────────────────────────────────
export 'src/mrz_camera_widget.dart';
export 'src/mrz_result_display_widget.dart';
export 'src/mrz_overlay_painter.dart';
export 'src/mrz_scanner_flow.dart';

// ── Utils ─────────────────────────────────────────────────────────────────────
export 'src/ocr_corrector.dart';
export 'src/image_preprocessor.dart';

// Re-export camera so consumers can use CameraDescription etc.
export 'package:camera/camera.dart' show CameraDescription, CameraLensDirection;
