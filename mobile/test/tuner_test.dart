import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/tuner.dart';

List<double> sine(double freq, int sampleRate, double seconds, [double amp = 0.8]) {
  final n = (sampleRate * seconds).floor();
  return List.generate(
    n,
    (i) => amp * math.sin(2 * math.pi * freq * i / sampleRate),
  );
}

void main() {
  test('freqToNote : La4 = A4, 0 cent', () {
    final n = freqToNote(440)!;
    expect(n.name, 'A');
    expect(n.octave, 4);
    expect(n.midi, 69);
    expect(n.cents, 0);
  });

  test('freqToNote : Do4 et Mi4', () {
    expect(freqToNote(261.63)!.name, 'C');
    expect(freqToNote(329.63)!.name, 'E');
    expect(freqToNote(329.63)!.octave, 4);
  });

  test('freqToNote : 445 Hz = A4 + ~19 cents', () {
    final n = freqToNote(445)!;
    expect(n.name, 'A');
    expect(n.cents, inInclusiveRange(18, 20));
  });

  test('freqToNote : invalide -> null', () {
    expect(freqToNote(0), isNull);
    expect(freqToNote(-10), isNull);
    expect(freqToNote(double.nan), isNull);
  });

  test('detectPitch : sinus 440 Hz', () {
    final f = detectPitch(sine(440, 44100, 0.2), 44100)!;
    expect(f, closeTo(440, 1));
  });

  test('detectPitch : Mi2 grave (82.41 Hz) guitare', () {
    final f = detectPitch(sine(82.41, 44100, 0.3), 44100)!;
    expect(f, closeTo(82.41, 0.5));
    final n = freqToNote(f)!;
    expect(n.name, 'E');
    expect(n.octave, 2);
  });

  test('detectPitch : silence -> null', () {
    expect(detectPitch(List.filled(2048, 0.0), 44100), isNull);
  });
}
