// ---------------------------------------------------------------------------
// Métronome : intervalles de temps purs (BPM -> ms), accents, tap tempo, et
// génération d'une piste de clics PCM16 (bouclable, timing sample-accurate).
// Logique pure, testée.
// ---------------------------------------------------------------------------

import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_edit.dart';

/// Durée d'un temps en ms.
double beatIntervalMs(double bpm) => 60000 / bpm;

/// Instant du n-ième temps (0-based) depuis le départ, en ms.
double beatTimeMs(double bpm, int beatIndex) => beatIndex * beatIntervalMs(bpm);

/// Le premier temps de chaque mesure est accentué.
bool isAccent(int beatIndex, int beatsPerBar) =>
    beatsPerBar > 0 && beatIndex % beatsPerBar == 0;

/// BPM depuis des taps (ms) : moyenne des intervalles valides (20..300 BPM).
int? bpmFromTaps(List<int> tapsMs) {
  if (tapsMs.length < 2) return null;
  final sorted = [...tapsMs]..sort();
  final intervals = [
    for (var i = 1; i < sorted.length; i++) sorted[i] - sorted[i - 1]
  ].where((d) => d >= 200 && d <= 3000).toList();
  if (intervals.isEmpty) return null;
  final mean = intervals.reduce((a, b) => a + b) / intervals.length;
  return (60000 / mean).round();
}

/// Durée d'une mesure en ms.
double barIntervalMs(double bpm, int beatsPerBar) =>
    beatsPerBar * beatIntervalMs(bpm);

/**
 * Génère une piste de clics PCM16 (mono) : `bars` mesures de `beatsPerBar`
 * temps à `bpm`, accent (1200 Hz) sur le 1er temps, clic normal (800 Hz).
 * Conçue pour être bouclée (LoopMode.all) : timing sample-accurate.
 */
Uint8List clickTrackPcm({
  required double bpm,
  required int beatsPerBar,
  required int bars,
  int sampleRate = 44100,
  int clickMs = 60,
}) {
  final beatSamples = (beatIntervalMs(bpm) * sampleRate / 1000).round();
  final totalBeats = bars * beatsPerBar;
  final total = totalBeats * beatSamples;
  final pcm = Int16List(total);
  final clickLen = (sampleRate * clickMs / 1000).round();
  for (var beat = 0; beat < totalBeats; beat++) {
    final accent = isAccent(beat, beatsPerBar);
    final freq = accent ? 1200.0 : 800.0;
    final offset = beat * beatSamples;
    for (var i = 0; i < clickLen && offset + i < total; i++) {
      final t = i / sampleRate;
      final env = math.min(1.0, i / (sampleRate * 0.005)) * math.exp(-t * 60);
      final s = (0.6 * env * math.sin(2 * math.pi * freq * t) * 32767).round();
      final idx = offset + i;
      pcm[idx] = (pcm[idx] + s).clamp(-32768, 32767);
    }
  }
  final bytes = Uint8List(total * 2);
  for (var i = 0; i < total; i++) {
    bytes[i * 2] = pcm[i] & 0xff;
    bytes[i * 2 + 1] = (pcm[i] >> 8) & 0xff;
  }
  return bytes;
}

/// Piste de clics complète en WAV (prête à être jouée/bouclée).
Uint8List clickTrackWav({
  required double bpm,
  required int beatsPerBar,
  required int bars,
  int sampleRate = 44100,
}) =>
    pcm16ToWav(
      clickTrackPcm(
        bpm: bpm,
        beatsPerBar: beatsPerBar,
        bars: bars,
        sampleRate: sampleRate,
      ),
      sampleRate,
      1,
    );
