// ---------------------------------------------------------------------------
// Mix multipiste — moteur de rendu pur Dart (testé), sur WAV PCM 16 bits.
// Une piste = plusieurs clips placés sur la timeline ; par piste : volume,
// pan (loi de puissance constante), mute/solo, automation volume/pan.
// ---------------------------------------------------------------------------

import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_edit.dart';

class AutomationPoint {
  final double tSec;
  final double value;
  const AutomationPoint(this.tSec, this.value);
}

class MixClipInput {
  final WavData source;
  final double startSec; // position sur la timeline du projet
  final double offsetSec; // point de départ dans le fichier source
  final double fadeIn;
  final double fadeOut;
  const MixClipInput({
    required this.source,
    this.startSec = 0,
    this.offsetSec = 0,
    this.fadeIn = 0,
    this.fadeOut = 0,
  });
  double get durationSec {
    final frames = source.frameCount - (offsetSec * source.sampleRate).round();
    return frames < 0 ? 0 : frames / source.sampleRate;
  }
}

// ---------------------------------------------------------------------------
// Biquad (RBJ audio EQ cookbook) : EQ 3 bandes + passe-haut, par piste.
// ---------------------------------------------------------------------------

class Biquad {
  final double b0, b1, b2, a1, a2; // a0 normalisé à 1
  const Biquad(this.b0, this.b1, this.b2, this.a1, this.a2);

  /// Forme directe II transposée ; [s] = état (x1, x2, y1, y2) mutable.
  double process(double x, List<double> s) {
    final y = b0 * x + s[0];
    s[0] = b1 * x - a1 * y + s[1];
    s[1] = b2 * x - a2 * y;
    return y;
  }

  static Biquad lowShelf(double freq, double gainDb, int sr) =>
      _shelf(freq, gainDb, sr, low: true);
  static Biquad highShelf(double freq, double gainDb, int sr) =>
      _shelf(freq, gainDb, sr, low: false);
  /// Peaking RBJ cookbook.
  static Biquad peaking(double freq, double gainDb, double q, int sr) {
    final w0 = 2 * math.pi * freq / sr;
    final alpha = math.sin(w0) / (2 * q);
    final a = math.pow(10, gainDb / 40);
    final a0 = 1 + alpha / a;
    return Biquad(
      (1 + alpha * a) / a0,
      -2 * math.cos(w0) / a0,
      (1 - alpha * a) / a0,
      -2 * math.cos(w0) / a0,
      (1 - alpha / a) / a0,
    );
  }

  /// Shelf RBJ cookbook (Q = 1/√2). [low=true] -> low shelf, sinon high shelf.
  static Biquad _shelf(double freq, double gainDb, int sr, {required bool low}) {
    final w0 = 2 * math.pi * freq / sr;
    final cosW0 = math.cos(w0);
    final a = math.pow(10, gainDb / 40);
    final alpha = math.sin(w0) / (2 * 0.7071);
    final twoSqrtAAlpha = 2 * math.sqrt(a) * alpha;
    final a0 = low
        ? (a + 1) + (a - 1) * cosW0 + twoSqrtAAlpha
        : (a + 1) - (a - 1) * cosW0 + twoSqrtAAlpha;
    final b0 = low
        ? a * ((a + 1) - (a - 1) * cosW0 + twoSqrtAAlpha) / a0
        : a * ((a + 1) + (a - 1) * cosW0 + twoSqrtAAlpha) / a0;
    final b1 = low
        ? 2 * a * ((a - 1) - (a + 1) * cosW0) / a0
        : -2 * a * ((a - 1) + (a + 1) * cosW0) / a0;
    final b2 = low
        ? a * ((a + 1) - (a - 1) * cosW0 - twoSqrtAAlpha) / a0
        : a * ((a + 1) + (a - 1) * cosW0 - twoSqrtAAlpha) / a0;
    final a1 = low
        ? -2 * ((a - 1) + (a + 1) * cosW0) / a0
        : 2 * ((a - 1) - (a + 1) * cosW0) / a0;
    final a2 = low
        ? ((a + 1) + (a - 1) * cosW0 - twoSqrtAAlpha) / a0
        : ((a + 1) - (a - 1) * cosW0 - twoSqrtAAlpha) / a0;
    return Biquad(b0, b1, b2, a1, a2);
  }

  /// Passe-haut Butterworth 2e ordre (Q = 1/√2).
  static Biquad highPass(double freq, int sr, [double q = 0.7071]) {
    final w0 = 2 * math.pi * freq / sr;
    final alpha = math.sin(w0) / (2 * q);
    final a0 = 1 + alpha;
    return Biquad(
      (1 + math.cos(w0)) / 2 / a0,
      -(1 + math.cos(w0)) / a0,
      (1 + math.cos(w0)) / 2 / a0,
      -2 * math.cos(w0) / a0,
      (1 - alpha) / a0,
    );
  }
}

/// EQ 3 bandes + passe-haut appliqués à une piste (gains en dB, 0 = neutre).
class TrackFx {
  final double lowDb;   //Low shelf 100 Hz
  final double midDb;   // peaking 1 kHz, Q 1
  final double highDb;  // high shelf 8 kHz
  final double highPassHz; // 0 = désactivé
  const TrackFx({
    this.lowDb = 0,
    this.midDb = 0,
    this.highDb = 0,
    this.highPassHz = 0,
  });

  bool get isNeutral =>
      lowDb == 0 && midDb == 0 && highDb == 0 && highPassHz == 0;

  factory TrackFx.fromDb(Map<String, dynamic> j) => TrackFx(
    lowDb: ((j['lowDb'] as num?) ?? 0).toDouble(),
    midDb: ((j['midDb'] as num?) ?? 0).toDouble(),
    highDb: ((j['highDb'] as num?) ?? 0).toDouble(),
    highPassHz: ((j['highPassHz'] as num?) ?? 0).toDouble(),
  );

  Map<String, dynamic> toDb() => {
    'lowDb': lowDb,
    'midDb': midDb,
    'highDb': highDb,
    'highPassHz': highPassHz,
  };

  /// Chaîne de filtres pour cette piste (dans l'ordre d'application).
  List<Biquad> chain(int sampleRate) => [
    if (highPassHz > 0) Biquad.highPass(highPassHz, sampleRate),
    if (lowDb != 0) Biquad.lowShelf(100, lowDb, sampleRate),
    if (midDb != 0) Biquad.peaking(1000, midDb, 1, sampleRate),
    if (highDb != 0) Biquad.highShelf(8000, highDb, sampleRate),
  ];
}

class MixTrackInput {
  final String label;
  final List<MixClipInput> clips;
  final bool muted;
  final bool solo;
  final double volume; // 0..1 (fader)
  final double pan; // -1..1
  final List<AutomationPoint> volumeAutomation;
  final List<AutomationPoint> panAutomation;
  final TrackFx fx;
  const MixTrackInput({
    required this.label,
    this.clips = const [],
    this.muted = false,
    this.solo = false,
    this.volume = 1.0,
    this.pan = 0.0,
    this.volumeAutomation = const [],
    this.panAutomation = const [],
    this.fx = const TrackFx(),
  });
}

/// Interpolation linéaire d'une automation (valeur maintenue aux extrémités).
double automationAt(List<AutomationPoint> points, double t) {
  if (points.isEmpty) return 1.0;
  final sorted = [...points]..sort((a, b) => a.tSec.compareTo(b.tSec));
  if (t <= sorted.first.tSec) return sorted.first.value;
  if (t >= sorted.last.tSec) return sorted.last.value;
  for (var i = 0; i < sorted.length - 1; i++) {
    final a = sorted[i], b = sorted[i + 1];
    if (t >= a.tSec && t <= b.tSec) {
      final f = (t - a.tSec) / (b.tSec - a.tSec);
      return a.value + (b.value - a.value) * f;
    }
  }
  return sorted.last.value;
}

/// Pan stéréo à puissance constante : pan -1..1 -> (l, r).
(List<double>, List<double>) panConst(double pan) {
  final p = pan.clamp(-1.0, 1.0);
  final angle = (p + 1) * math.pi / 4;
  return ([math.cos(angle)], [math.sin(angle)]);
}

class StereoBuffer {
  final Float32List left;
  final Float32List right;
  const StereoBuffer(this.left, this.right);
  int get frameCount => left.length;
}

/// Rend le mix : sommation stéréo 32 bits flottant de toutes les pistes.
StereoBuffer renderMix(List<MixTrackInput> tracks, int sampleRate) {
  final anySolo = tracks.any((t) => t.solo);
  var totalFrames = 0;
  for (final t in tracks) {
    if (t.muted || (anySolo && !t.solo)) continue;
    for (final c in t.clips) {
      final end = ((c.startSec + c.durationSec) * sampleRate).ceil();
      if (end > totalFrames) totalFrames = end;
    }
  }
  final left = Float32List(totalFrames);
  final right = Float32List(totalFrames);

  for (final t in tracks) {
    if (t.muted || (anySolo && !t.solo)) continue;
    // Chaîne de filtres de la piste (EQ + passe-haut), état par filtre.
    final fxChain = t.fx.chain(sampleRate);
    final fxState = [for (final _ in fxChain) [0.0, 0.0]];
    for (final clip in t.clips) {
      final src = clip.source;
      final srcOffset = (clip.offsetSec * src.sampleRate).round();
      final srcFrames = src.frameCount - srcOffset;
      if (srcFrames <= 0) continue;
      final startFrame = (clip.startSec * sampleRate).round();
      final fadeInFrames = (clip.fadeIn * sampleRate).round();
      final fadeOutFrames = (clip.fadeOut * sampleRate).round();

      for (var i = 0; i < srcFrames; i++) {
        final outFrame = startFrame + i;
        if (outFrame >= totalFrames) break;
        final tSec = outFrame / sampleRate;
        final vol = t.volume * automationAt(t.volumeAutomation, tSec);
        final pan = t.panAutomation.isEmpty
            ? t.pan
            : automationAt(t.panAutomation, tSec);
        final (pl, pr) = panConst(pan);
        var g = vol;
        if (fadeInFrames > 0 && i < fadeInFrames) {
          g *= (i + 1) / (fadeInFrames + 1);
        }
        if (fadeOutFrames > 0 && i >= srcFrames - fadeOutFrames) {
          g *= (srcFrames - i) / (fadeOutFrames + 1);
        }
        var mono = src.numChannels == 1
            ? src.channels[0][srcOffset + i]
            : (src.channels[0][srcOffset + i] + src.channels[1][srcOffset + i]) / 2;
        for (var f = 0; f < fxChain.length; f++) {
          mono = fxChain[f].process(mono, fxState[f]);
        }
        left[outFrame] += mono * g * pl[0];
        right[outFrame] += mono * g * pr[0];
      }
    }
  }
  return StereoBuffer(left, right);
}

/// Rend et encode en WAV 16 bits stéréo.
Uint8List mixToWav(List<MixTrackInput> tracks, int sampleRate) {
  final mix = renderMix(tracks, sampleRate);
  return encodeWav([mix.left, mix.right], sampleRate);
}
