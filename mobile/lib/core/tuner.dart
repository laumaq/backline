// ---------------------------------------------------------------------------
// Accordeur : fréquence -> note (La4 = 440 Hz) + écart en cents, et détection
// de hauteur par autocorrélation avec interpolation parabolique.
// Logique pure, testée (sinus synthétisés).
// ---------------------------------------------------------------------------

import 'dart:math' as math;

const List<String> noteNames = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
];

const double a4 = 440;

class NoteInfo {
  final String name;
  final int octave;
  final int midi;
  final int cents;
  final double freq;
  const NoteInfo({
    required this.name,
    required this.octave,
    required this.midi,
    required this.cents,
    required this.freq,
  });
}

/// Fréquence -> note tempérée la plus proche + écart en cents (-50..+50).
NoteInfo? freqToNote(double freq) {
  if (!freq.isFinite || freq <= 0) return null;
  final midiFloat = 69 + 12 * math.log(freq / a4) / math.ln2;
  final midi = midiFloat.round();
  final cents = ((midiFloat - midi) * 100).round();
  final name = noteNames[((midi % 12) + 12) % 12];
  final octave = (midi / 12).floor() - 1;
  return NoteInfo(name: name, octave: octave, midi: midi, cents: cents, freq: freq);
}

/// Détection de hauteur par autocorrélation normalisée (plus petit lag proche
/// du max = période fondamentale), affinée par interpolation parabolique.
double? detectPitch(
  List<double> samples,
  int sampleRate, {
  double minFreq = 40,
  double maxFreq = 1200,
}) {
  final n = samples.length;
  final minLag = math.max(2, (sampleRate / maxFreq).floor());
  final maxLag = math.min(n - 1, (sampleRate / minFreq).ceil());
  if (maxLag <= minLag) return null;

  var mean = 0.0;
  for (final s in samples) {
    mean += s;
  }
  mean /= n;

  double corrAt(int lag) {
    var corr = 0.0, e0 = 0.0, e1 = 0.0;
    for (var i = 0; i + lag < n; i++) {
      final a = samples[i] - mean;
      final b = samples[i + lag] - mean;
      corr += a * b;
      e0 += a * a;
      e1 += b * b;
    }
    return (e0 > 0 && e1 > 0) ? corr / math.sqrt(e0 * e1) : 0.0;
  }

  var bestCorr = 0.0;
  for (var lag = minLag; lag <= maxLag; lag++) {
    bestCorr = math.max(bestCorr, corrAt(lag));
  }
  if (bestCorr < 0.3) return null;

  var bestLag = -1;
  for (var lag = minLag; lag <= maxLag; lag++) {
    if (corrAt(lag) >= bestCorr - 0.02) {
      bestLag = lag;
      break;
    }
  }
  if (bestLag < 0) return null;

  var refined = bestLag.toDouble();
  if (bestLag > minLag && bestLag < maxLag) {
    final y0 = corrAt(bestLag - 1), y1 = corrAt(bestLag), y2 = corrAt(bestLag + 1);
    final denom = y0 - 2 * y1 + y2;
    if (denom.abs() > 1e-9) {
      refined = bestLag + 0.5 * (y0 - y2) / denom;
    }
  }
  return sampleRate / refined;
}
