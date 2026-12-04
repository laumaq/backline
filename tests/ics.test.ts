import { test } from "node:test";
import assert from "node:assert/strict";
import { buildIcs, icsDate, icsEscape } from "../src/lib/ics.ts";

test("icsEscape échappe ; , \\ et retours à la ligne", () => {
  assert.equal(icsEscape("a;b,c\\d\ne"), "a\\;b\\,c\\\\d\\ne");
});

test("icsDate formate en UTC AAAAMMJJTHHMMSSZ", () => {
  const d = new Date(Date.UTC(2026, 5, 15, 18, 30, 0));
  assert.equal(icsDate(d), "20260615T183000Z");
});

test("buildIcs produit un VCALENDAR/VEVENT valide", () => {
  const ics = buildIcs({
    uid: "abc-123",
    summary: "Répète — Set été",
    startsAt: new Date(Date.UTC(2026, 11, 10, 19, 0, 0)),
    durationMinutes: 180,
    place: "Le Hangar; Rue 12",
    description: "Préparer Corbo-rageux\n nuevo set",
  });
  assert.ok(ics.startsWith("BEGIN:VCALENDAR\r\n"));
  assert.ok(ics.endsWith("END:VCALENDAR\r\n"));
  assert.ok(ics.includes("VERSION:2.0"));
  assert.ok(ics.includes("UID:abc-123@bsa-portail"));
  assert.ok(ics.includes("DTSTART:20261210T190000Z"));
  assert.ok(ics.includes("DTEND:20261210T220000Z")); // +180 min
  assert.ok(ics.includes("SUMMARY:Répète — Set été"));
  assert.ok(ics.includes("LOCATION:Le Hangar\\; Rue 12"));
  assert.ok(ics.includes("DESCRIPTION:Préparer Corbo-rageux\\n nuevo set"));
});

test("buildIcs durée par défaut 120 min", () => {
  const ics = buildIcs({
    uid: "x",
    summary: "t",
    startsAt: new Date(Date.UTC(2026, 0, 1, 20, 0, 0)),
  });
  assert.ok(ics.includes("DTEND:20260101T220000Z"));
});
