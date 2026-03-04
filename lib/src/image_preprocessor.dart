import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Image preprocessing utilities that improve OCR accuracy on MRZ zones.
///
/// Applied before feeding frames to ML Kit. All operations are performed on
/// the GPU via Flutter's Canvas API — no external image packages required.
class ImagePreprocessor {
  ImagePreprocessor._();

  /// Crop [imageFile] to the region most likely to contain the MRZ zone.
  ///
  /// The MRZ zone occupies roughly the bottom 25 % of a TD3 passport page
  /// and the bottom 20 % of a TD1 ID card. We crop conservatively (bottom
  /// 30 %) so we never clip valid lines.
  ///
  /// Returns a new [File] written to the system temp directory.
  static Future<File> cropMrzRegion(
    File imageFile, {
    double mrzHeightFraction = 0.30,
  }) async {
    final bytes = await imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final srcW = image.width.toDouble();
    final srcH = image.height.toDouble();
    final cropTop = srcH * (1.0 - mrzHeightFraction);
    final cropH = srcH * mrzHeightFraction;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, cropTop, srcW, cropH),
      Rect.fromLTWH(0, 0, srcW, cropH),
      Paint(),
    );

    final cropped =
        await recorder.endRecording().toImage(srcW.round(), cropH.round());

    final byteData = await cropped.toByteData(format: ui.ImageByteFormat.png);

    image.dispose();
    cropped.dispose();

    final outFile = await _tmpFile('mrz_crop_');
    await outFile.writeAsBytes(byteData!.buffer.asUint8List());
    return outFile;
  }

  /// Apply a simple contrast-boost pass to the image.
  ///
  /// Uses a colour matrix to increase contrast and convert to greyscale —
  /// both of which significantly improve OCR-B recognition accuracy in
  /// suboptimal lighting.
  ///
  /// [factor] — contrast multiplier (1.0 = no change, 1.5 = 50 % boost).
  static Future<File> boostContrast(
    File imageFile, {
    double factor = 1.4,
  }) async {
    final bytes = await imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Greyscale + contrast colour filter
    final t = (1.0 - factor) / 2 * 255;
    final paint = Paint()
      ..colorFilter = ColorFilter.matrix(<double>[
        0.299 * factor,
        0.587 * factor,
        0.114 * factor,
        0,
        t,
        0.299 * factor,
        0.587 * factor,
        0.114 * factor,
        0,
        t,
        0.299 * factor,
        0.587 * factor,
        0.114 * factor,
        0,
        t,
        0,
        0,
        0,
        1,
        0,
      ]);

    canvas.drawImage(image, Offset.zero, paint);

    final processed =
        await recorder.endRecording().toImage(image.width, image.height);

    final byteData = await processed.toByteData(format: ui.ImageByteFormat.png);

    image.dispose();
    processed.dispose();

    final outFile = await _tmpFile('mrz_contrast_');
    await outFile.writeAsBytes(byteData!.buffer.asUint8List());
    return outFile;
  }

  /// Downscale image if its width exceeds [maxWidth]. Preserves aspect ratio.
  /// Returns a new [File] in temp dir, or null if no downscaling was needed.
  static Future<File?> downscaleIfNeeded(
    File imageFile, {
    required int maxWidth,
  }) async {
    final bytes = await imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final w = image.width;
    final h = image.height;
    image.dispose();

    if (w <= maxWidth) return null;

    final scale = maxWidth / w;
    final newW = maxWidth;
    final newH = (h * scale).round().clamp(1, 0xFFFF);

    final codec2 = await ui.instantiateImageCodec(bytes);
    final frame2 = await codec2.getNextFrame();
    final src = frame2.image;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      src,
      Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      Rect.fromLTWH(0, 0, newW.toDouble(), newH.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final scaled =
        await recorder.endRecording().toImage(newW, newH);
    final byteData = await scaled.toByteData(format: ui.ImageByteFormat.png);
    src.dispose();
    scaled.dispose();

    final outFile = await _tmpFile('mrz_downscale_');
    await outFile.writeAsBytes(byteData!.buffer.asUint8List());
    return outFile;
  }

  // ── Private ────────────────────────────────────────────────────────────────

  static final _secureRandom = Random.secure();

  static Future<File> _tmpFile(String prefix) async {
    final dir = Directory.systemTemp;
    final hex = List.generate(
      16,
      (_) => _secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return File('${dir.path}/$prefix$hex.png');
  }
}
