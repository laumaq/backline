import 'package:flutter_test/flutter_test.dart';
import 'package:bsa_portail/core/format.dart';

void main() {
  test('fmt formate en mm:ss', () {
    expect(fmt(0), '00:00');
    expect(fmt(5), '00:05');
    expect(fmt(65), '01:05');
    expect(fmt(3600), '60:00');
    expect(fmt(-12), '00:00');
  });

  test('fmtDuration m:ss ou h:mm:ss', () {
    expect(fmtDuration(0), '0:00');
    expect(fmtDuration(65), '1:05');
    expect(fmtDuration(3600), '1:00:00');
    expect(fmtDuration(double.infinity), '0:00');
  });

  test('fmtCs ajoute les centièmes', () {
    expect(fmtCs(0), '00:00.00');
    expect(fmtCs(65.37), '01:05.37');
  });

  test('tsToSec convertit mm:ss', () {
    expect(tsToSec('01:05'), 65);
    expect(tsToSec('12:34'), 754);
  });

  test('frDate formate en JJ/MM/AAAA', () {
    expect(frDate('2026-03-15'), '15/03/2026');
  });
}
