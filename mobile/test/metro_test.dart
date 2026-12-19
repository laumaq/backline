import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/metro.dart';

void main() {
  test('beatIntervalMs : 120 BPM = 500 ms', () {
    expect(beatIntervalMs(120), 500);
    expect(beatIntervalMs(90), closeTo(666.6667, 0.001));
  });

  test('beatTimeMs', () {
    expect(beatTimeMs(120, 0), 0);
    expect(beatTimeMs(120, 4), 2000);
  });

  test('isAccent : premier temps de chaque mesure', () {
    expect(isAccent(0, 4), isTrue);
    expect(isAccent(1, 4), isFalse);
    expect(isAccent(4, 4), isTrue);
    expect(isAccent(3, 3), isTrue);
  });

  test('bpmFromTaps : 4 taps à 500 ms -> 120 BPM', () {
    expect(bpmFromTaps([0, 500, 1000, 1500]), 120);
  });

  test('bpmFromTaps : < 2 taps -> null', () {
    expect(bpmFromTaps([123]), isNull);
    expect(bpmFromTaps([]), isNull);
  });

  test('clickTrackPcm : durée = bars x temps x intervalle', () {
    // 2 mesures de 4 temps à 120 BPM = 8 x 500 ms = 4 s à 44100 Hz.
    final pcm = clickTrackPcm(bpm: 120, beatsPerBar: 4, bars: 2, sampleRate: 44100);
    expect(pcm.lengthInBytes, 4 * 44100 * 2);
  });

  test('clickTrackPcm : pics d\'énergie au début de chaque temps, accent au 1er', () {
    const sr = 44100;
    final pcm = clickTrackPcm(bpm: 120, beatsPerBar: 4, bars: 1, sampleRate: sr);
    final samples = Int16List.view(pcm.buffer);
    double energy(int from, int to) {
      var e = 0.0;
      for (var i = from; i < to && i < samples.length; i++) {
        e += samples[i] * samples[i];
      }
      return e;
    }
    final beat = (sr * 500 / 1000).round(); // 500 ms
    // Chaque temps a de l'énergie dans sa première fenêtre de 20 ms…
    for (var b = 0; b < 4; b++) {
      expect(energy(b * beat, b * beat + sr * 20 ~/ 1000), greaterThan(1e6));
    }
    // …et le 1er temps (accent 1200 Hz) est plus fort que le 2e (800 Hz).
    expect(energy(0, sr * 20 ~/ 1000), greaterThan(energy(beat, beat + sr * 20 ~/ 1000)));
    // Entre deux temps (fenêtre tardive), quasi silence.
    expect(energy(beat - sr * 30 ~/ 1000, beat - sr * 10 ~/ 1000), lessThan(1e4));
  });

  test('clickTrackWav : en-tête WAV valide', () {
    final wav = clickTrackWav(bpm: 100, beatsPerBar: 4, bars: 1);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(wav.lengthInBytes, greaterThan(44));
  });
}
