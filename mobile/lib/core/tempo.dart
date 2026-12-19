// ---------------------------------------------------------------------------
// Tempo & mesures (port Dart de src/lib/tempo.ts côté web)
// ---------------------------------------------------------------------------


import 'dart:math' as math;
import 'dart:typed_data';
class SecRange {
  final double startSec;
  final double endSec;
  const SecRange(this.startSec, this.endSec);
}

/// Mesure/temps (1-based) à partir d'un temps en secondes.
({int bar, int beat, double beatFloat}) measureOf(
  double sec,
  double bpm, {
  double offsetSec = 0,
  int beatsPerBar = 4,
}) {
  final beatDur = 60 / bpm;
  final t = sec - offsetSec < 0 ? 0 : sec - offsetSec;
  final beatIndex = t / beatDur;
  final bar = (beatIndex / beatsPerBar).floor() + 1;
  final beatFloat = (beatIndex % beatsPerBar) + 1;
  return (bar: bar, beat: beatFloat.floor(), beatFloat: beatFloat);
}

/// "M12.3"
String fmtMeasure(
  double sec,
  double bpm, {
  double offsetSec = 0,
  int beatsPerBar = 4,
}) {
  final m = measureOf(sec, bpm, offsetSec: offsetSec, beatsPerBar: beatsPerBar);
  return 'M${m.bar}.${m.beat}';
}

/// Plage de mesures [startBar, endBar) (1-based, fin exclue) -> secondes.
SecRange measureRangeToSeconds(
  int startBar,
  int endBar,
  double bpm, {
  double offsetSec = 0,
  int beatsPerBar = 4,
}) {
  final barDuration = (60 / bpm) * beatsPerBar;
  return SecRange(
    offsetSec + (startBar - 1) * barDuration,
    offsetSec + endBar * barDuration,
  );
}

// ---------------------------------------------------------------------------
// Détection de tempo (port Dart de estimateBpm côté web) : enveloppe RMS,
// onset strength = diff positif lissée, autocorrélation normalisée sur la
// plage [minBpm, maxBpm], plus petit lag proche du max = tempo fondamental.
// ---------------------------------------------------------------------------

/// Estime le tempo (BPM) d'un canal mono, ou null si indiscernable.
double? estimateBpm(
  Float32List channel,
  int sampleRate, {
  double minBpm = 60,
  double maxBpm = 200,
}) {
  final hop = math.max(1, (sampleRate * 0.01).round()); // fenêtre ~10 ms
  final n = channel.length ~/ hop;
  if (n < 20) return null;

  // Enveloppe RMS
  final env = Float64List(n);
  for (var i = 0; i < n; i++) {
    var s = 0.0;
    final start = i * hop;
    for (var j = 0; j < hop; j++) {
      final v = channel[start + j];
      s += v * v;
    }
    env[i] = math.sqrt(s / hop);
  }
  var mean = 0.0;
  for (var i = 0; i < n; i++) {
    mean += env[i];
  }
  mean /= n;
  if (mean < 1e-4) return null; // silence

  // Onset strength = diff positif de l'enveloppe, lissé (~50 ms)
  final raw = Float64List(n);
  for (var i = 1; i < n; i++) {
    raw[i] = math.max(0, env[i] - env[i - 1]);
  }
  const smoothWin = 5;
  final onset = Float64List(n);
  for (var i = 0; i < n; i++) {
    var s = 0.0;
    var c = 0;
    for (var j = math.max(0, i - smoothWin); j <= math.min(n - 1, i + smoothWin); j++) {
      s += raw[j];
      c++;
    }
    onset[i] = s / c;
  }

  final fps = sampleRate / hop; // ~100 images/s
  final lagMin = math.max(1, ((fps * 60) / maxBpm).floor());
  final lagMax = math.min(n - 1, ((fps * 60) / minBpm).ceil());

  // Autocorrélation normalisée
  final r = List<double?>.filled(n, null);
  var maxR = 0.0;
  for (var lag = lagMin; lag <= lagMax; lag++) {
    var num = 0.0, e1 = 0.0, e2 = 0.0;
    for (var i = 0; i + lag < n; i++) {
      num += onset[i] * onset[i + lag];
      e1 += onset[i] * onset[i];
      e2 += onset[i + lag] * onset[i + lag];
    }
    final den = math.sqrt(e1 * e2);
    final val = den > 0 ? num / den : 0.0;
    r[lag] = val;
    if (val > maxR) maxR = val;
  }
  if (maxR < 0.05) return null;

  // Parmi les lags proches du max, le plus petit (tempo fondamental)
  var bestLag = lagMin;
  for (var lag = lagMin; lag <= lagMax; lag++) {
    if ((r[lag] ?? 0) >= maxR - 0.02) {
      bestLag = lag;
      break;
    }
  }
  final bpm = (fps * 60) / bestLag;
  return (bpm * 10).round() / 10;
}
