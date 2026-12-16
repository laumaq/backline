import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:bsa_portail/core/audio_edit.dart';
import 'package:bsa_portail/core/mix.dart';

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
}
