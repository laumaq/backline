// ---------------------------------------------------------------------------
// Export calendrier (.ics) pour les répètes et concerts — fonction pure.
// ---------------------------------------------------------------------------

/** Échappe une valeur texte selon RFC 5545. */
export function icsEscape(text: string): string {
  return text
    .replace(/\\/g, "\\\\")
    .replace(/;/g, "\\;")
    .replace(/,/g, "\\,")
    .replace(/\r?\n/g, "\\n");
}

/** Formate un Date en UTC au format ICS : AAAAMMJJTHHMMSSZ. */
export function icsDate(date: Date): string {
  const p = (n: number) => String(n).padStart(2, "0");
  return (
    `${date.getUTCFullYear()}${p(date.getUTCMonth() + 1)}${p(date.getUTCDate())}` +
    `T${p(date.getUTCHours())}${p(date.getUTCMinutes())}${p(date.getUTCSeconds())}Z`
  );
}

export type IcsEventInput = {
  uid: string;
  summary: string;
  startsAt: Date;
  /** Durée en minutes (défaut : 120). */
  durationMinutes?: number;
  place?: string | null;
  description?: string | null;
};

/** Construit un VCALENDAR contenant un VEVENT. */
export function buildIcs(ev: IcsEventInput): string {
  const durationMin = ev.durationMinutes ?? 120;
  const end = new Date(ev.startsAt.getTime() + durationMin * 60_000);
  const now = icsDate(new Date());
  const lines = [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//BSA-portail//Planning//FR",
    "CALSCALE:GREGORIAN",
    "BEGIN:VEVENT",
    `UID:${ev.uid}@bsa-portail`,
    `DTSTAMP:${now}`,
    `DTSTART:${icsDate(ev.startsAt)}`,
    `DTEND:${icsDate(end)}`,
    `SUMMARY:${icsEscape(ev.summary)}`,
  ];
  if (ev.place) lines.push(`LOCATION:${icsEscape(ev.place)}`);
  if (ev.description) lines.push(`DESCRIPTION:${icsEscape(ev.description)}`);
  lines.push("END:VEVENT", "END:VCALENDAR");
  // RFC 5545 : lignes repliées à 75 octets, séparateur CRLF
  return lines
    .map((l) =>
      l.length <= 75
        ? l
        : l.slice(0, 75) + "\r\n " + l.slice(75)
    )
    .join("\r\n") + "\r\n";
}
