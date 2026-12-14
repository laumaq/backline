// ---------------------------------------------------------------------------
// Pyramide de peaks pour la waveform mobile (évite de décoder tout le fichier :
// on décode en 8 kHz mono via ffmpeg puis on calcule les peaks en Dart pur).
// ---------------------------------------------------------------------------

import 'dart:math' as math;
import 'dart:typed_data';

/// Niveau 0 : [bucketCount] barres = max(|x|) par bucket, normalisé 0..1.
Float32List computePeaks(Float32List samples, int bucketCount) {
  final peaks = Float32List(bucketCount);
  if (samples.isEmpty || bucketCount <= 0) return peaks;
  final per = samples.length / bucketCount;
  for (var b = 0; b < bucketCount; b++) {
    final start = (b * per).floor();
    final end = math.min(samples.length, ((b + 1) * per).ceil());
    var m = 0.0;
    for (var i = start; i < end; i++) {
      final v = samples[i].abs();
      if (v > m) m = v;
    }
    peaks[b] = m;
  }
  var max = 0.0;
  for (final v in peaks) {
    if (v > max) max = v;
  }
  if (max > 0) {
    for (var b = 0; b < bucketCount; b++) {
      peaks[b] /= max;
    }
  }
  return peaks;
}

/// Pyramide multi-résolution : chaque niveau regroupe [factor] barres du
/// précédent (niveau 0 = pleine résolution).
List<Float32List> buildPeakPyramid(
  Float32List samples, {
  int baseBuckets = 2000,
  int factor = 4,
  int levels = 4,
}) {
  final pyramid = <Float32List>[computePeaks(samples, baseBuckets)];
  for (var l = 1; l < levels; l++) {
    final prev = pyramid[l - 1];
    final n = math.max(1, (prev.length / factor).ceil());
    final next = Float32List(n);
    for (var i = 0; i < n; i++) {
      final a = i * factor;
      final b = math.min(prev.length, a + factor);
      var m = 0.0;
      for (var j = a; j < b; j++) {
        if (prev[j] > m) m = prev[j];
      }
      next[i] = m;
    }
    pyramid.add(next);
  }
  return pyramid;
}
