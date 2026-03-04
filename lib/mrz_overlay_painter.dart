import 'dart:math';

import 'package:flutter/material.dart';
import 'package:mrz_scanner_flutter/src/mrz_format.dart';

/// [CustomPainter] that draws the MRZ scanning overlay.
///
/// Renders:
///   - Semi-transparent dark mask outside the document window
///   - Rounded document aperture sized to the selected [MrzFormat]
///   - Animated corner brackets
///   - Animated horizontal scan line
///
/// Use [MrzOverlayPainter] inside a [CustomPaint] widget wrapped in an
/// [AnimatedBuilder] for a live scanning effect.
class MrzOverlayPainter extends CustomPainter {
  const MrzOverlayPainter({
    required this.format,
    required this.animationValue,
    this.indicatorColor = const Color(0xFF00E5FF),
    this.overlayColor = const Color(0xCC000000),
    this.strokeWidth = 3.0,
  });

  /// Which document type to size the aperture for.
  final MrzFormat format;

  /// 0.0–1.0 animation progress for the scan line.
  final double animationValue;

  /// Colour for corner brackets and scan line.
  final Color indicatorColor;

  /// Colour for the dark mask outside the aperture.
  final Color overlayColor;

  final double strokeWidth;

  // ── Geometry ────────────────────────────────────────────────────────────────

  /// Aspect ratios (width/height) per ICAO Doc 9303:
  ///   TD1 (ID-1)  : 85.60 mm × 53.98 mm → 1.586
  ///   TD2 (ID-2)  : 105.0 mm × 74.0  mm → 1.419
  ///   TD3 (ID-3)  : passport — layout varies; booklet page ≈ 1.414
  static double _aspectRatio(MrzFormat f) => switch (f) {
        MrzFormat.td1 => 85.60 / 53.98, // 1.586
        MrzFormat.td2 => 105.0 / 74.0, // 1.419
        MrzFormat.td3 => 1.42,
      };

  Rect _apertureRect(Size size) {
    const hPad = 0.06; // 6 % horizontal padding on each side
    final w = size.width * (1.0 - hPad * 2);
    final h = w / _aspectRatio(format);
    final l = size.width * hPad;
    final t = (size.height - h) / 2;
    return Rect.fromLTWH(l, t, w, h);
  }

  // ── Paint ───────────────────────────────────────────────────────────────────

  @override
  void paint(Canvas canvas, Size size) {
    final aperture = _apertureRect(size);
    const radius = Radius.circular(10.0);

    // ── Mask ──────────────────────────────────────────────────────────────
    final maskPaint = Paint()
      ..color = overlayColor
      ..style = PaintingStyle.fill;

    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
        Path()..addRRect(RRect.fromRectAndRadius(aperture, radius)),
      ),
      maskPaint,
    );

    // ── Corner brackets ────────────────────────────────────────────────────
    _drawCorners(canvas, aperture);

    // ── Scan line ──────────────────────────────────────────────────────────
    _drawScanLine(canvas, aperture);
  }

  void _drawCorners(Canvas canvas, Rect r) {
    const cr = 12.0; // corner arc radius
    const arm = 24.0; // bracket arm length
    const off = 2.5; // outset from aperture edge

    final paint = Paint()
      ..color = indicatorColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 1
      ..strokeCap = StrokeCap.round;

    // Helper: draw one corner arc + two arms
    void corner(
      Offset arcCenter,
      double startAngle,
      Offset hStart,
      Offset hEnd,
      Offset vStart,
      Offset vEnd,
    ) {
      canvas.drawArc(
        Rect.fromCircle(center: arcCenter, radius: cr),
        startAngle,
        pi / 2,
        false,
        paint,
      );
      canvas.drawLine(hStart, hEnd, paint);
      canvas.drawLine(vStart, vEnd, paint);
    }

    // Top-left
    corner(
      Offset(r.left + cr - off, r.top + cr - off),
      pi,
      Offset(r.left + cr - off, r.top - off),
      Offset(r.left + cr - off + arm, r.top - off),
      Offset(r.left - off, r.top + cr - off),
      Offset(r.left - off, r.top + cr - off + arm),
    );

    // Top-right
    corner(
      Offset(r.right - cr + off, r.top + cr - off),
      -pi / 2,
      Offset(r.right - cr + off, r.top - off),
      Offset(r.right - cr + off - arm, r.top - off),
      Offset(r.right + off, r.top + cr - off),
      Offset(r.right + off, r.top + cr - off + arm),
    );

    // Bottom-left
    corner(
      Offset(r.left + cr - off, r.bottom - cr + off),
      pi / 2,
      Offset(r.left + cr - off, r.bottom + off),
      Offset(r.left + cr - off + arm, r.bottom + off),
      Offset(r.left - off, r.bottom - cr + off),
      Offset(r.left - off, r.bottom - cr + off - arm),
    );

    // Bottom-right
    corner(
      Offset(r.right - cr + off, r.bottom - cr + off),
      0,
      Offset(r.right - cr + off, r.bottom + off),
      Offset(r.right - cr + off - arm, r.bottom + off),
      Offset(r.right + off, r.bottom - cr + off),
      Offset(r.right + off, r.bottom - cr + off - arm),
    );
  }

  void _drawScanLine(Canvas canvas, Rect r) {
    final y = r.top + r.height * animationValue;
    final linePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          indicatorColor.withOpacity(0.0),
          indicatorColor.withOpacity(0.85),
          indicatorColor.withOpacity(0.0),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(Rect.fromLTWH(r.left, y - 10, r.width, 20))
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(r.left, y), Offset(r.right, y), linePaint);
  }

  @override
  bool shouldRepaint(MrzOverlayPainter old) =>
      old.animationValue != animationValue ||
      old.format != format ||
      old.indicatorColor != indicatorColor;
}
