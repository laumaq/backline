import 'dart:typed_data';

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/audio_edit.dart';
import 'package:backline/core/mix.dart';

WavData mono(double value, int frames, [int sr = 8000]) =>
    WavData(sr, 1, [Float32List(frames)..fillRange(0, frames, value)]);

void main() {
  test('automationAt : interpolation linéaire et maintien aux bords', () {
    const pts = [
      AutomationPoint(1, 0.0),
      AutomationPoint(3, 1.0),
    ];
    expect(automationAt(pts, 0), 0.0);
    expect(automationAt(pts, 2), closeTo(0.5, 1e-9));
    expect(automationAt(pts, 5), 1.0);
    expect(automationAt(const [], 2), 1.0);
  });

  test('panConst : centre = -3dB, extrêmes = plein d\'un côté', () {
    final (cl, cr) = panConst(0);
    expect(cl[0], closeTo(cr[0], 1e-9));
    expect(cl[0], closeTo(0.7071, 1e-3));
    final (ll, lr) = panConst(-1);
    expect(ll[0], closeTo(1.0, 1e-9));
    expect(lr[0], closeTo(0.0, 1e-9));
  });

  test('renderMix : deux pistes mono à 0.5 sommées au centre', () {
    final tracks = [
      MixTrackInput(label: 'a', clips: [MixClipInput(source: mono(0.5, 800))]),
      MixTrackInput(label: 'b', clips: [MixClipInput(source: mono(0.5, 800))]),
    ];
    final mix = renderMix(tracks, 8000);
    expect(mix.frameCount, 800);
    expect(mix.left[0], closeTo(0.5 * 0.7071 + 0.5 * 0.7071, 1e-3));
    expect(mix.right[0], closeTo(mix.left[0], 1e-9));
  });

  test('renderMix : mute et solo', () {
    final a = MixTrackInput(label: 'a', clips: [MixClipInput(source: mono(0.5, 400))]);
    final b = MixTrackInput(
      label: 'b',
      solo: true,
      clips: [MixClipInput(source: mono(0.25, 400))],
    );
    final mix = renderMix([a, b], 8000);
    expect(mix.left[0], closeTo(0.25 * 0.7071, 1e-3)); // seule la piste solo
    final mix2 = renderMix([
      MixTrackInput(label: 'a', muted: true, clips: [MixClipInput(source: mono(0.5, 400))]),
      MixTrackInput(label: 'b', clips: [MixClipInput(source: mono(0.25, 400))]),
    ], 8000);
    expect(mix2.left[0], closeTo(0.25 * 0.7071, 1e-3)); // a mutée
  });

  test('renderMix : clip décalé + volume + pan à droite', () {
    final track = MixTrackInput(
      label: 'x',
      volume: 0.5,
      pan: 1,
      clips: [MixClipInput(source: mono(1.0, 400), startSec: 0.05)], // 400 frames @8000
    );
    final mix = renderMix([track], 8000);
    expect(mix.frameCount, 800); // 0.05s + 0.05s = 400+400
    expect(mix.left[0], 0.0); // rien avant le début du clip
    expect(mix.left[400], closeTo(0.0, 1e-6)); // pan à droite -> gauche ~0
    expect(mix.right[400], closeTo(0.5, 1e-3)); // volume 0.5, pan droit
  });

  test('renderMix : automation de volume en fondu', () {
    final track = MixTrackInput(
      label: 'x',
      clips: [MixClipInput(source: mono(1.0, 800))],
      volumeAutomation: const [AutomationPoint(0, 1.0), AutomationPoint(0.1, 0.0)],
    );
    final mix = renderMix([track], 8000);
    expect(mix.left[0], closeTo(1.0 * 0.7071, 1e-3));
    expect(mix.left[400], closeTo(0.5 * 0.7071, 1e-3)); // t=0.05 -> gain 0.5
    expect(mix.left[799], closeTo(0.0, 1e-3));
  });

  test('mixToWav : produit un WAV stéréo valide décodable', () {
    final tracks = [
      MixTrackInput(label: 'a', clips: [MixClipInput(source: mono(0.5, 800))]),
    ];
    final wav = mixToWav(tracks, 8000);
    expect(isWav(wav), isTrue);
    final back = decodeWav(wav);
    expect(back.numChannels, 2);
    expect(back.sampleRate, 8000);
    expect(back.frameCount, 800);
    expect(back.channels[0][0], closeTo(0.5 * 0.7071, 1e-2));
  });

// ---------------------------------------------------------------------------
// M2 : EQ 3 bandes + passe-haut (Biquad RBJ)
// ---------------------------------------------------------------------------

WavData _sineWav(double freq, int sr, double seconds) {
  final n = (sr * seconds).round();
  final ch = Float32List(n);
  for (var i = 0; i < n; i++) {
    ch[i] = 0.8 * math.sin(2 * math.pi * freq * i / sr);
  }
  return WavData(sr, 1, [ch]);
}

double _rms(WavData w, [int skip = 0]) {
  final ch = w.channels[0];
  var e = 0.0;
  final from = skip > 0 ? ch.length - skip : 0;
  for (var i = from; i < ch.length; i++) {
    e += ch[i] * ch[i];
  }
  return math.sqrt(e / (ch.length - from));
}

MixTrackInput _oneTrack(WavData src, TrackFx fx) => MixTrackInput(
      label: 't',
      clips: [MixClipInput(source: src)],
      fx: fx,
    );

test('EQ low shelf +6 dB : booste 50 Hz, laisse 1 kHz', () {
  const sr = 44100;
  final fx = TrackFx(lowDb: 6);
  final low = renderMix([_oneTrack(_sineWav(50, sr, 0.3), fx)], sr);
  final high = renderMix([_oneTrack(_sineWav(1000, sr, 0.3), fx)], sr);
  final refLow = renderMix([_oneTrack(_sineWav(50, sr, 0.3), const TrackFx())], sr);
  final refHigh = renderMix([_oneTrack(_sineWav(1000, sr, 0.3), const TrackFx())], sr);
  // 50 Hz x ~2 (+6 dB), 1 kHz quasi inchangé (±10 %).
  expect(low.left.sublist(sr ~/ 10).reduce(math.max) / refLow.left.sublist(sr ~/ 10).reduce(math.max), closeTo(2.0, 0.25));
  expect(high.left.sublist(sr ~/ 10).reduce(math.max) / refHigh.left.sublist(sr ~/ 10).reduce(math.max), closeTo(1.0, 0.1));
});

test('EQ mid peaking +6 dB à 1 kHz : booste 1 kHz, pas 100 Hz', () {
  const sr = 44100;
  final fx = TrackFx(midDb: 6);
  final at1k = renderMix([_oneTrack(_sineWav(1000, sr, 0.3), fx)], sr);
  final at100 = renderMix([_oneTrack(_sineWav(100, sr, 0.3), fx)], sr);
  final ref1k = renderMix([_oneTrack(_sineWav(1000, sr, 0.3), const TrackFx())], sr);
  final ref100 = renderMix([_oneTrack(_sineWav(100, sr, 0.3), const TrackFx())], sr);
  expect(at1k.left.sublist(sr ~/ 10).reduce(math.max) / ref1k.left.sublist(sr ~/ 10).reduce(math.max), closeTo(2.0, 0.3));
  expect(at100.left.sublist(sr ~/ 10).reduce(math.max) / ref100.left.sublist(sr ~/ 10).reduce(math.max), closeTo(1.0, 0.15));
});

test('EQ high shelf +6 dB : booste 10 kHz', () {
  const sr = 44100;
  final fx = TrackFx(highDb: 6);
  final at10k = renderMix([_oneTrack(_sineWav(10000, sr, 0.3), fx)], sr);
  final ref = renderMix([_oneTrack(_sineWav(10000, sr, 0.3), const TrackFx())], sr);
  expect(at10k.left.sublist(sr ~/ 10).reduce(math.max) / ref.left.sublist(sr ~/ 10).reduce(math.max), closeTo(2.0, 0.35));
});

test('Passe-haut 200 Hz : coupe 50 Hz, garde 1 kHz', () {
  const sr = 44100;
  final fx = TrackFx(highPassHz: 200);
  final low = renderMix([_oneTrack(_sineWav(50, sr, 0.3), fx)], sr);
  final high = renderMix([_oneTrack(_sineWav(1000, sr, 0.3), fx)], sr);
  final refLow = renderMix([_oneTrack(_sineWav(50, sr, 0.3), const TrackFx())], sr);
  final refHigh = renderMix([_oneTrack(_sineWav(1000, sr, 0.3), const TrackFx())], sr);
  final gLow = low.left.sublist(sr ~/ 10).reduce(math.max) / refLow.left.sublist(sr ~/ 10).reduce(math.max);
  final gHigh = high.left.sublist(sr ~/ 10).reduce(math.max) / refHigh.left.sublist(sr ~/ 10).reduce(math.max);
  expect(gLow, lessThan(0.2)); // -14 dB mini à 50 Hz sous la coupure
  expect(gHigh, closeTo(1.0, 0.05));
});

test('fx neutre = bit-identique au rendu sans fx', () {
  const sr = 44100;
  final src = _sineWav(440, sr, 0.1);
  final a = renderMix([_oneTrack(src, const TrackFx())], sr);
  final b = renderMix([_oneTrack(src, const TrackFx(lowDb: 0, highPassHz: 0))], sr);
  expect(a.left.length, b.left.length);
  for (var i = 0; i < a.left.length; i++) {
    expect(a.left[i], b.left[i]);
  }
});
}
