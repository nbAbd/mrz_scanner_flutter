import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'image_preprocessor.dart';
import 'mrz_parser.dart';
import 'mrz_result.dart';
import 'mrz_format.dart';
import 'scan_exception.dart';

/// MrzScanner — manual photo capture with two-pass OCR strategy.
///
/// Pass 1: Run ML Kit on the original camera JPEG (most reliable — native SDK
///         handles EXIF orientation and is optimized for raw camera output).
/// Pass 2: If pass 1 finds no text, retry with contrast-boosted image.
///
/// No cropping is applied — the user already frames the card via the overlay.
class MrzScanner {
  MrzScanner({
    this.preferFrontCamera = false,
    this.enableTorch = false,
    this.targetFormat = MrzFormat.td1,
  });

  final bool preferFrontCamera;
  bool enableTorch;
  final MrzFormat targetFormat;

  CameraController? _cameraController;
  TextRecognizer? _recognizer;

  CameraController? get cameraController => _cameraController;
  bool get isTorchOn => enableTorch;

  Future<void> initialize() async {
    _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } catch (e) {
      throw ScanException(
        ScanErrorCode.noCameraAvailable,
        'Failed to enumerate cameras.',
        cause: e,
      );
    }
    if (cameras.isEmpty) {
      throw const ScanException(
        ScanErrorCode.noCameraAvailable,
        'No cameras found on this device.',
      );
    }

    final lensDir = preferFrontCamera
        ? CameraLensDirection.front
        : CameraLensDirection.back;
    final camera = cameras.firstWhere(
      (c) => c.lensDirection == lensDir,
      orElse: () => cameras.first,
    );

    _cameraController = CameraController(
      camera,
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    try {
      await _cameraController!.initialize();
    } catch (e) {
      throw ScanException(
        ScanErrorCode.cameraInitFailed,
        'CameraController.initialize() failed.',
        cause: e,
      );
    }

    try {
      await _cameraController!.setFocusMode(FocusMode.auto);
    } catch (_) {}
    try {
      await _cameraController!.setExposureMode(ExposureMode.auto);
    } catch (_) {}

    if (enableTorch) await _setTorch(true);
  }

  Future<XFile?> capturePhoto() async {
    _assertInitialized();
    try {
      // Direct focus and exposure to the centre of the frame where the
      // overlay guide positions the card. Without this, the camera may
      // focus on a background object or use average metering, yielding a
      // blurry / underexposed MRZ zone.
      try {
        await _cameraController!.setFocusPoint(const Offset(0.5, 0.5));
        await _cameraController!.setExposurePoint(const Offset(0.5, 0.5));
      } catch (_) {}

      // Give the AF system time to lock onto the card surface.
      // 400 ms covers the AF settle time on most devices (budget phones
      // may need up to 500 ms, but we keep it short to feel responsive).
      await Future.delayed(const Duration(milliseconds: 400));

      return await _cameraController!.takePicture();
    } catch (e) {
      if (kDebugMode) debugPrint('[MrzScanner] takePicture error: $e');
      return null;
    }
  }

  /// Two-pass OCR strategy:
  ///   1. Run ML Kit on the original file (JPEG from camera / gallery).
  ///      This is the most reliable path — native ML Kit handles EXIF, full
  ///      resolution, no re-encoding.
  ///   2. If pass 1 returns empty text, try again with a contrast-boosted copy.
  ///      This helps with low-contrast / glare-heavy plastic ID cards.
  ///
  /// No cropping is performed — the overlay already guides the user to frame
  /// the card. Cropping to "bottom 30 %" was actively destroying the MRZ zone
  /// because the card is centred, not bottom-aligned.
  Future<MrzResult> processCapturedImage(File imageFile) async {
    if (!imageFile.existsSync()) {
      throw const ScanException(
        ScanErrorCode.imageReadFailed,
        'Image file not found or inaccessible.',
      );
    }

    _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

    // ── Pass 1: original image ─────────────────────────────────────────────
    final pass1Text = await _runOcr(imageFile);

    if (pass1Text.isNotEmpty) {
      final result = MrzParser.tryParse(pass1Text);
      if (result != null) {
        await _hapticSuccess();
        return result;
      }
      // Text found but MRZ parse failed — still try pass 2 in case contrast
      // boost yields cleaner MRZ lines.
    }

    // ── Pass 2: contrast-boosted image ─────────────────────────────────────
    File? boostedFile;
    try {
      boostedFile = await ImagePreprocessor.boostContrast(imageFile);
    } catch (e) {
      if (kDebugMode) debugPrint('[MrzScanner] contrast boost failed: $e');
    }

    if (boostedFile != null) {
      try {
        final pass2Text = await _runOcr(boostedFile);

        if (pass2Text.isNotEmpty) {
          final result = MrzParser.tryParse(pass2Text);
          if (result != null) {
            await _hapticSuccess();
            return result;
          }
        }
      } finally {
        _deleteSilently(boostedFile);
      }
    }

    // ── Both passes failed ─────────────────────────────────────────────────
    // If pass 1 had text but MRZ parse failed, give a more specific error.
    if (pass1Text.isNotEmpty) {
      throw const ScanException(
        ScanErrorCode.noMrzDetected,
        'Text found but no valid MRZ detected. '
            'Make sure the MRZ zone (the lines with <<< characters) '
            'is clearly visible.',
      );
    }

    throw const ScanException(
      ScanErrorCode.noMrzDetected,
      'No text found in image. Try better lighting and focus.',
    );
  }

  /// Run ML Kit OCR on [file] and return the recognized text (may be empty).
  /// Never throws — returns empty string on failure.
  Future<String> _runOcr(File file) async {
    try {
      final recognized = await _recognizer!
          .processImage(InputImage.fromFile(file));
      return recognized.text.trim();
    } catch (e) {
      if (kDebugMode) debugPrint('[MrzScanner] OCR error: $e');
      return '';
    }
  }

  Future<MrzResult?> captureAndProcess() async {
    final file = await capturePhoto();
    if (file == null) return null;
    return processCapturedImage(File(file.path));
  }

  Future<void> toggleTorch() async {
    _assertInitialized();
    enableTorch = !enableTorch;
    await _setTorch(enableTorch);
  }

  Future<void> _setTorch(bool on) async {
    try {
      await _cameraController!
          .setFlashMode(on ? FlashMode.torch : FlashMode.off);
    } catch (_) {}
  }

  /// Open the system gallery picker and return the selected image file,
  /// or null if the user cancelled.
  Future<File?> pickGalleryImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return null;
    return File(picked.path);
  }

  /// Pick an image from gallery AND process it in one call.
  /// Throws [ScanException] if no image is selected or OCR fails.
  Future<MrzResult> scanFromGallery() async {
    final file = await pickGalleryImage();
    if (file == null) {
      throw const ScanException(
        ScanErrorCode.imageReadFailed,
        'No image selected from gallery.',
      );
    }
    return processCapturedImage(file);
  }

  Future<MrzResult> scanFile(File file) async {
    return processCapturedImage(file);
  }

  Future<void> dispose() async {
    await _cameraController?.dispose();
    await _recognizer?.close();
    _cameraController = null;
    _recognizer = null;
  }

  void _assertInitialized() {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized) {
      throw const ScanException(
        ScanErrorCode.cameraInitFailed,
        'MrzScanner.initialize() must be called before use.',
      );
    }
  }

  Future<void> _hapticSuccess() async {
    try {
      await HapticFeedback.mediumImpact();
      await Future.delayed(const Duration(milliseconds: 80));
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  void _deleteSilently(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }
}
