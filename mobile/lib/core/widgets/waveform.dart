import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Waveform restylée « soleil noir » : barres arrondies, partie jouée en
/// dégradé ambre→orange, playhead lumineux.
class WaveformPainter extends CustomPainter {
  final Float32List peaks;
  final double positionSec;
  final double durationSec;
  final Color baseColor;
  final Gradient playedGradient;
  final double playheadWidth;

  WaveformPainter({
    required this.peaks,
    required this.positionSec,
    required this.durationSec,
    required this.baseColor,
    required this.playedGradient,
    this.playheadWidth = 2.5,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final barW = size.width / peaks.length;
    final radius = math.max(1.0, barW * 0.4);
    final playX = durationSec > 0
        ? (positionSec / durationSec) * size.width
        : 0.0;

    final basePaint = Paint()
      ..style = PaintingStyle.fill
      ..color = baseColor.withValues(alpha: 0.35);
    final playedPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = playedGradient.createShader(
        Rect.fromLTWH(0, 0, math.max(playX, 1), size.height),
      );

    for (var i = 0; i < peaks.length; i++) {
      final x = i * barW;
      final h = (peaks[i] * size.height * 0.92).clamp(2.0, size.height);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, (size.height - h) / 2, barW.clamp(1.0, 4.0), h),
        Radius.circular(radius),
      );
      canvas.drawRRect(rect, x <= playX ? playedPaint : basePaint);
    }

    // Playhead
    if (durationSec > 0 && positionSec > 0 && positionSec < durationSec) {
      final ph = Paint()
        ..color = Colors.white
        ..strokeWidth = playheadWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(playX, 2), Offset(playX, size.height - 2), ph);
    }
  }

  @override
  bool shouldRepaint(covariant WaveformPainter old) =>
      old.positionSec != positionSec ||
      old.peaks != peaks ||
      old.durationSec != durationSec;
}
