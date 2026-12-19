// Batterie de tests du tempo & mesures — miroir de tests/tempo.test.ts (web).
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/tempo.dart';

// Génère une piste de "clics" à un tempo donné (burst de bruit décroissant)
Float32List clickTrack(double bpm, [double seconds = 8, int sampleRate = 8000]) {
  final n = (seconds * sampleRate).floor();
  final out = Float32List(n);
  final interval = (60 / bpm) * sampleRate;
  final rng = math.Random(42);
  for (var start = 0.0; start < n; start += interval) {
    final s0 = start.floor();
    final len = math.min((sampleRate * 0.05).floor(), n - s0);
    for (var i = 0; i < len; i++) {
      out[s0 + i] += (rng.nextDouble() * 2 - 1) * math.exp(-i / (sampleRate * 0.01));
    }
  }
  return out;
}

void main() {
  test('estimateBpm détecte ~120 BPM', () {
    final bpm = estimateBpm(clickTrack(120), 8000);
    expect(bpm, isNotNull);
    expect((bpm! - 120).abs(), lessThanOrEqualTo(2), reason: 'obtenu $bpm');
  });

  test('estimateBpm détecte ~90 BPM', () {
    final bpm = estimateBpm(clickTrack(90), 8000);
    expect(bpm, isNotNull);
    expect((bpm! - 90).abs(), lessThanOrEqualTo(2), reason: 'obtenu $bpm');
  });

  test('estimateBpm retourne null sur du silence', () {
    expect(estimateBpm(Float32List(8000 * 4), 8000), isNull);
  });

  test('estimateBpm retourne null sur un signal trop court', () {
    expect(estimateBpm(Float32List(100), 8000), isNull);
  });

  test('measureOf : début = M1.1', () {
    final m = measureOf(0, 120);
    expect(m.bar, 1);
    expect(m.beat, 1);
    expect(m.beatFloat, 1);
  });

  test('measureOf à 120 BPM : 1 temps = 0.5 s, 4 temps = 1 mesure', () {
    final m = measureOf(2.0, 120);
    expect(m.bar, 2);
    expect(m.beat, 1);
    final m2 = measureOf(0.5, 120);
    expect(m2.bar, 1);
    expect(m2.beat, 2);
  });

  test('measureOf respecte l\'offset de départ', () {
    final m = measureOf(1.0, 120, offsetSec: 1.0);
    expect(m.bar, 1);
    expect(m.beat, 1);
  });

  test('measureOf en 3/4', () {
    final m = measureOf(1.5, 120, beatsPerBar: 3);
    expect(m.bar, 2);
    expect(m.beat, 1);
  });

  test('fmtMeasure formate M{mesure}.{temps}', () {
    expect(fmtMeasure(2.0, 120), 'M2.1');
    expect(fmtMeasure(0.75, 120), 'M1.2');
  });

  test('measureRangeToSeconds convertit les bornes de la structure', () {
    final r = measureRangeToSeconds(3, 4, 120, offsetSec: 1);
    expect(r.startSec, 5);
    expect(r.endSec, 9);
  });
}
