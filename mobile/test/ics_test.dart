import 'package:flutter_test/flutter_test.dart';
import 'package:bsa_portail/core/ics.dart';

void main() {
  test('icsEscape échappe ; , \\ et retours à la ligne', () {
    expect(icsEscape('a;b,c\\d\ne'), 'a\\;b\\,c\\\\d\\ne');
  });

  test('icsDate formate en UTC', () {
    expect(icsDate(DateTime.utc(2026, 6, 15, 18, 30)), '20260615T183000Z');
  });

  test('buildIcs produit un VEVENT valide', () {
    final ics = buildIcs(
      uid: 'abc-123',
      summary: 'Répète — Set été',
      startsAt: DateTime.utc(2026, 12, 10, 19, 0),
      durationMinutes: 180,
      place: 'Le Hangar; Rue 12',
      description: 'Préparer Corbo\n nouveau set',
    );
    expect(ics.startsWith('BEGIN:VCALENDAR\r\n'), isTrue);
    expect(ics.endsWith('END:VCALENDAR\r\n'), isTrue);
    expect(ics.contains('UID:abc-123@bsa-portail'), isTrue);
    expect(ics.contains('DTSTART:20261210T190000Z'), isTrue);
    expect(ics.contains('DTEND:20261210T220000Z'), isTrue);
    expect(ics.contains('LOCATION:Le Hangar\\; Rue 12'), isTrue);
    expect(ics.contains('DESCRIPTION:Préparer Corbo\\n nouveau set'), isTrue);
  });
}
