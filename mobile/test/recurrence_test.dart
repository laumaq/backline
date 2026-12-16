import 'package:flutter_test/flutter_test.dart';
import 'package:bsa_portail/core/recurrence.dart';

void main() {
  final start = DateTime(2026, 12, 15, 20, 0); // mardi

  test('none -> une seule occurrence', () {
    expect(expandRecurrence(start, 'none'), [start]);
  });

  test('weekly x4', () {
    final r = expandRecurrence(start, 'weekly', count: 4);
    expect(r.length, 4);
    expect(r[1], DateTime(2026, 12, 22, 20, 0));
    expect(r[3], DateTime(2027, 1, 5, 20, 0));
  });

  test('daily avec until inclus', () {
    final r = expandRecurrence(
      start,
      'daily',
      until: DateTime(2026, 12, 18),
    );
    expect(r.length, 4); // 15,16,17,18
    expect(r.last.day, 18);
  });

  test('monthly : 31 janvier -> 28 février (2026 non bissextile)', () {
    final r = expandRecurrence(DateTime(2026, 1, 31, 20), 'monthly', count: 3);
    expect(r[1], DateTime(2026, 2, 28, 20));
    expect(r[2], DateTime(2026, 3, 31, 20)); // retour au 31 en mars
  });

  test('indéfini = horizon 52', () {
    final r = expandRecurrence(start, 'weekly');
    expect(r.length, indefiniteHorizon);
  });

  test('count prioritaire sur until', () {
    final r = expandRecurrence(start, 'daily', until: DateTime(2027, 1, 1), count: 3);
    expect(r.length, 3);
  });
}
