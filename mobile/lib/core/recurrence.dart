// ---------------------------------------------------------------------------
// Récurrence des répétitions — expansion pure (testée) en occurrences
// horodatées. Règle : none / daily / weekly / monthly, avec fin :
// nombre d'occurrences, date de fin, ou indéfini (horizon 52 occurrences).
// ---------------------------------------------------------------------------

const int indefiniteHorizon = 52;

/// Calcule les dates des occurrences (la première = [start]).
/// [until] inclus ; [count] = nombre total d'occurrences (start comprise) ;
/// les deux à null = indéfini (horizon [indefiniteHorizon]).
List<DateTime> expandRecurrence(
  DateTime start,
  String rule, {
  DateTime? until,
  int? count,
}) {
  if (rule == 'none') return [start];
  final total = count ?? indefiniteHorizon;
  final out = <DateTime>[start];
  var current = start;
  while (out.length < total) {
    final next = _next(current, rule, anchorDay: start.day);
    if (next == null) break;
    if (until != null && next.isAfter(until.add(const Duration(days: 1)))) {
      break;
    }
    out.add(next);
    current = next;
  }
  return out;
}

DateTime? _next(DateTime d, String rule, {int? anchorDay}) {
  switch (rule) {
    case 'daily':
      return d.add(const Duration(days: 1));
    case 'weekly':
      return d.add(const Duration(days: 7));
    case 'monthly':
      var month = d.month + 1;
      var year = d.year;
      if (month > 12) {
        month = 1;
        year++;
      }
      // ancré sur le jour d'origine : 31 janv. -> 28 fév. -> 31 mars
      var day = anchorDay ?? d.day;
      final daysInMonth = DateTime(year, month + 1, 0).day;
      if (day > daysInMonth) day = daysInMonth;
      return DateTime(year, month, day, d.hour, d.minute);
    default:
      return null;
  }
}
