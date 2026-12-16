// ---------------------------------------------------------------------------
// Récurrence des répétitions — expansion pure (miroir de mobile/lib/core/recurrence.dart)
// ---------------------------------------------------------------------------

export const INDEFINITE_HORIZON = 52;

export type RecurrenceRule = "none" | "daily" | "weekly" | "monthly";

/** Occurrences horodatées (la première = start). until inclus ; count = total. */
export function expandRecurrence(
  start: Date,
  rule: RecurrenceRule,
  until?: Date | null,
  count?: number | null
): Date[] {
  if (rule === "none") return [start];
  const total = count ?? INDEFINITE_HORIZON;
  const out: Date[] = [start];
  let current = start;
  while (out.length < total) {
    const next = nextOccurrence(current, rule, start.getDate());
    if (!next) break;
    if (until && next.getTime() > until.getTime() + 24 * 3600 * 1000) break;
    out.push(next);
    current = next;
  }
  return out;
}

function nextOccurrence(d: Date, rule: RecurrenceRule, anchorDay: number): Date | null {
  switch (rule) {
    case "daily":
      return new Date(d.getTime() + 24 * 3600 * 1000);
    case "weekly":
      return new Date(d.getTime() + 7 * 24 * 3600 * 1000);
    case "monthly": {
      let month = d.getMonth() + 1;
      let year = d.getFullYear();
      if (month > 11) {
        month = 0;
        year++;
      }
      let day = anchorDay;
      const daysInMonth = new Date(year, month + 1, 0).getDate();
      if (day > daysInMonth) day = daysInMonth;
      return new Date(year, month, day, d.getHours(), d.getMinutes());
    }
    default:
      return null;
  }
}
