import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:bsa_portail/core/audio_edit.dart';
import 'package:bsa_portail/core/tempo.dart';

const sr = 1000; // 1 échantillon = 1 ms

Float32List ramp(int n, [double amp = 1]) {
  final out = Float32List(n);
  for (var i = 0; i < n; i++) out[i] = amp * (i + 1) / n;
  return out;
}

Float32List constant(int n, double v) => Float32List(n)..fillRange(0, n, v);

void main() {
  test('resolveSplice borne les plages et calcule la longueur de sortie', () {
    final plan = resolveSplice(
      100,
      50,
      sr,
      SpliceOptions(
        startSec: 0.01,
        endSec: 0.05,
        srcStartSec: 0.02,
        srcEndSec: 0.04,
      ),
    );
    expect(plan.s0, 10);
    expect(plan.s1, 50);
    expect(plan.a0, 20);
    expect(plan.a1, 40);
    expect(plan.insertLen, 20);
    expect(plan.outLen, 80);
    expect(plan.fStart, 0);
    expect(plan.fEnd, 0);
  });

  test('resolveSplice refuse une zone ou un extrait vide', () {
    expect(
      () => resolveSplice(
        100,
        50,
        sr,
        SpliceOptions(
          startSec: 0.05,
          endSec: 0.05,
          srcStartSec: 0,
          srcEndSec: 0.01,
        ),
      ),
      throwsArgumentError,
    );
    expect(
      () => resolveSplice(
        100,
        50,
        sr,
        SpliceOptions(
          startSec: 0,
          endSec: 0.01,
          srcStartSec: 0.02,
          srcEndSec: 0.02,
        ),
      ),
      throwsArgumentError,
    );
  });

  test('spliceChannel sans fondu remplace exactement la zone', () {
    final out = spliceChannel(
      ramp(100),
      constant(20, 0.5),
      sr,
      SpliceOptions(
        startSec: 0.01,
        endSec: 0.05,
        srcStartSec: 0,
        srcEndSec: 0.02,
      ),
    );
    expect(out.length, 80);
    expect(out.sublist(0, 10), isNot(contains(0.5)));
    expect(out.sublist(10, 30), everyElement(0.5));
  });

  test('spliceChannel applique le gain à l\'extrait', () {
    final out = spliceChannel(
      constant(100, 0.2),
      constant(10, 0.25),
      sr,
      SpliceOptions(
        startSec: 0.02,
        endSec: 0.04,
        srcStartSec: 0,
        srcEndSec: 0.01,
        gain: 2,
      ),
    );
    expect(out.sublist(20, 30), everyElement(0.5));
  });

  test('spliceChannel avec crossfade mélange les jonctions', () {
    final out = spliceChannel(
      constant(100, 1),
      constant(20, 0),
      sr,
      SpliceOptions(
        startSec: 0.02,
        endSec: 0.04,
        srcStartSec: 0,
        srcEndSec: 0.02,
        fadeSec: 0.01,
      ),
    );
    expect(out.length, 100);
    final entering = out.sublist(10, 20);
    for (var i = 1; i < entering.length; i++) {
      expect(entering[i], lessThan(entering[i - 1]));
    }
    expect(out.sublist(20, 30), everyElement(0));
    final leaving = out.sublist(30, 40);
    for (var i = 1; i < leaving.length; i++) {
      expect(leaving[i], greaterThan(leaving[i - 1]));
    }
    expect(out.sublist(40), everyElement(1));
  });

  test('spliceChannel borne le fondu à la moitié de l\'extrait', () {
    final plan = resolveSplice(
      1000,
      10,
      sr,
      SpliceOptions(
        startSec: 0.1,
        endSec: 0.2,
        srcStartSec: 0,
        srcEndSec: 0.01,
        fadeSec: 0.5,
      ),
    );
    expect(plan.fStart, 5);
    expect(plan.fEnd, 5);
  });

  test('rmsOf / peakOf / levelMatchGain', () {
    expect(rmsOf(constant(100, 0.5), 0, 100), closeTo(0.5, 1e-6));
    expect(peakOf(constant(100, -0.5), 0, 100), closeTo(0.5, 1e-6));
    expect(
      levelMatchGain(constant(100, 0.05), rmsOf(constant(100, 0.4), 0, 100)),
      closeTo(8, 1e-6),
    );
    expect(levelMatchGain(constant(100, 0.9), 1.0), closeTo(0.99 / 0.9, 1e-6));
    expect(levelMatchGain(Float32List(10), 0.5), 1);
  });

  test('encodeWav + decodeWav (round-trip)', () {
    final wav = encodeWav([constant(100, 0.5), constant(100, -0.5)], 8000);
    expect(wav.length, 44 + 100 * 2 * 2);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    final dv = ByteData.sublistView(wav);
    expect(dv.getUint16(22, Endian.little), 2);
    expect(dv.getUint32(24, Endian.little), 8000);
    expect(dv.getInt16(44, Endian.little), (0.5 * 0x7fff).round());

    final back = decodeWav(wav);
    expect(back.sampleRate, 8000);
    expect(back.numChannels, 2);
    expect(back.frameCount, 100);
    expect(back.channels[0][0], closeTo(0.5, 1e-6));
    expect(back.channels[1][0], closeTo(-0.5, 1e-6));
  });

  test('measureRangeToSeconds convertit les mesures en secondes', () {
    // 120 BPM, 4/4 -> 1 mesure = 2 s ; offset 1 s
    final r = measureRangeToSeconds(3, 5, 120, offsetSec: 1, beatsPerBar: 4);
    expect(r.startSec, closeTo(5, 1e-9));
    expect(r.endSec, closeTo(11, 1e-9));
  });

  test('pcm16ToWav encapsule du PCM brut en WAV valide', () {
    // 4 échantillons mono 16 bits : 0, +max, -max, 0
    final pcm = Uint8List(8);
    final pv = ByteData.sublistView(pcm);
    pv.setInt16(0, 0, Endian.little);
    pv.setInt16(2, 0x7fff, Endian.little);
    pv.setInt16(4, -0x8000, Endian.little);
    pv.setInt16(6, 0, Endian.little);

    expect(isWav(pcm), isFalse);
    final wav = pcm16ToWav(pcm, 44100, 1);
    expect(isWav(wav), isTrue);
    expect(wav.length, 44 + 8);

    final back = decodeWav(wav);
    expect(back.sampleRate, 44100);
    expect(back.numChannels, 1);
    expect(back.frameCount, 4);
    expect(back.channels[0][1], closeTo(1.0, 1e-3));
    expect(back.channels[0][2], closeTo(-1.0, 1e-3));
  });
}
