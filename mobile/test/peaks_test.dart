import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:bsa_portail/core/peaks.dart';

void main() {
  test('computePeaks normalise en 0..1', () {
    final samples = Float32List.fromList([0.1, -0.5, 0.25, 0.0]);
    final peaks = computePeaks(samples, 2);
    expect(peaks.length, 2);
    expect(peaks[0], closeTo(0.5 / 0.5, 1e-6)); // max du bucket 0 = 0.5
    expect(peaks[1], closeTo(0.25 / 0.5, 1e-6));
  });

  test('computePeaks silence -> zéros', () {
    final peaks = computePeaks(Float32List(100), 10);
    expect(peaks, everyElement(0));
  });

  test('buildPeakPyramid regroupe par facteur', () {
    final samples = Float32List.fromList(
      List.generate(1600, (i) => (i % 100) / 100 - 0.5),
    );
    final pyramid = buildPeakPyramid(
      samples,
      baseBuckets: 1600,
      factor: 4,
      levels: 3,
    );
    expect(pyramid.length, 3);
    expect(pyramid[0].length, 1600);
    expect(pyramid[1].length, 400);
    expect(pyramid[2].length, 100);
    // le max d'un groupe est conservé au niveau supérieur
    expect(
      pyramid[1][0],
      closeTo(pyramid[0].sublist(0, 4).reduce((a, b) => a > b ? a : b), 1e-6),
    );
  });
}
