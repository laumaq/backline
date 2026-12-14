// ---------------------------------------------------------------------------
// Export calendrier (.ics) — port Dart de src/lib/ics.ts (mêmes règles RFC 5545).
// ---------------------------------------------------------------------------

/// Échappe une valeur texte selon RFC 5545.
String icsEscape(String text) => text
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll(RegExp(r'\r?\n'), '\\n');

/// Date en UTC au format ICS : AAAAMMJJTHHMMSSZ.
String icsDate(DateTime date) {
  final utc = date.toUtc();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${utc.year}${p(utc.month)}${p(utc.day)}'
      'T${p(utc.hour)}${p(utc.minute)}${p(utc.second)}Z';
}

/// Construit un VCALENDAR contenant un VEVENT (séparateur CRLF, lignes <= 75 octets).
String buildIcs({
  required String uid,
  required String summary,
  required DateTime startsAt,
  int durationMinutes = 120,
  String? place,
  String? description,
}) {
  final end = startsAt.toUtc().add(Duration(minutes: durationMinutes));
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//BSA-portail//Planning//FR',
    'CALSCALE:GREGORIAN',
    'BEGIN:VEVENT',
    'UID:$uid@bsa-portail',
    'DTSTAMP:${icsDate(DateTime.now())}',
    'DTSTART:${icsDate(startsAt)}',
    'DTEND:${icsDate(end)}',
    'SUMMARY:${icsEscape(summary)}',
  ];
  if (place != null && place.isNotEmpty) {
    lines.add('LOCATION:${icsEscape(place)}');
  }
  if (description != null && description.isNotEmpty) {
    lines.add('DESCRIPTION:${icsEscape(description)}');
  }
  lines.addAll(['END:VEVENT', 'END:VCALENDAR']);
  return '${lines.map((l) => l.length <= 75 ? l : '${l.substring(0, 75)}\r\n ${l.substring(75)}').join('\r\n')}\r\n';
}
