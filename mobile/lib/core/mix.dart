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

class MixTrackInput {
  final String label;
  final List<MixClipInput> clips;
  final bool muted;
  final bool solo;
  final double volume; // 0..1 (fader)
  final double pan; // -1..1
  final List<AutomationPoint> volumeAutomation;
  final List<AutomationPoint> panAutomation;
  const MixTrackInput({
    required this.label,
    this.clips = const [],
    this.muted = false,
    this.solo = false,
    this.volume = 1.0,
    this.pan = 0.0,
    this.volumeAutomation = const [],
    this.panAutomation = const [],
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
        final mono = src.numChannels == 1
            ? src.channels[0][srcOffset + i]
            : (src.channels[0][srcOffset + i] + src.channels[1][srcOffset + i]) / 2;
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
