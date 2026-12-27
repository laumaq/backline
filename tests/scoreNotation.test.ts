import test from "node:test";
import assert from "node:assert/strict";
import {
  diatonicStep,
  effectiveAccidental,
  insertNoteAt,
  keySigInfo,
  layoutScore,
  noteAt,
  notationDuration,
  removeNote,
  stepToPitch,
  updateNote,
} from "../src/lib/scoreNotation.ts";
import { emptyScore, type ScoreData } from "../src/lib/score.ts";

test("diatonicStep : mi4 (64) = step de base 0, do4 = -2, sol4 = 5", () => {
  // do4 = 60 -> octave 4, lettre 0 -> 4*7 = 28 ; mi4 = 64 -> 4*7+2 = 30
  assert.equal(diatonicStep(64) - diatonicStep(60), 2);
  assert.equal(diatonicStep(67) - diatonicStep(64), 2); // sol4 = mi + 2 pas
});

test("keySigInfo : 2 dièses = F et C", () => {
  const k = keySigInfo(2);
  assert.deepEqual(k.sharps, [5, 0]);
  assert.deepEqual(k.flats, []);
  const k2 = keySigInfo(-3);
  assert.deepEqual(k2.flats, [10, 3, 8]);
});

test("effectiveAccidental : armure de ré majeur (2#) rend fa# automatiquement", () => {
  // fa4 = 65 (pc 5 = F) -> dièse via armure
  assert.equal(effectiveAccidental({ p: 65, s: 0, d: 1, v: 1 }, 2), "sharp");
  // mi4 = 64 (pc 4 = E) -> rien
  assert.equal(effectiveAccidental({ p: 64, s: 0, d: 1, v: 1 }, 2), null);
  // altération explicite prioritaire
  assert.equal(effectiveAccidental({ p: 65, s: 0, d: 1, v: 1, acc: "natural" }, 2), "natural");
});

test("notationDuration : snap sur ronde..double croche", () => {
  assert.equal(notationDuration(1), 1);
  assert.equal(notationDuration(0.9), 1);
  assert.equal(notationDuration(0.3), 0.25);
  assert.equal(notationDuration(3), 2);
});

test("layoutScore : découpe en mesures de 4/4, batterie = portée percussion", () => {
  const s: ScoreData = {
    version: 1,
    tempo: 120,
    keySig: 2,
    timeSig: [4, 4],
    lanes: [
      {
        instrument: "piano",
        notes: [
          { p: 65, s: 0, d: 1, v: 1 },
          { p: 64, s: 4, d: 1, v: 1 },
        ],
      },
      { instrument: "drums", notes: [{ p: 36, s: 0, d: 1, v: 1 }] },
    ],
  };
  const n = layoutScore(s);
  assert.equal(n.clef, "treble");
  assert.equal(n.lanes.length, 2); // piste batterie incluse
  assert.equal(n.lanes[1].percu, true);
  assert.equal(n.lanes[0].measures.length, 2);
  assert.equal(n.lanes[0].measures[0].notes.length, 1);
  assert.equal(n.lanes[0].measures[0].notes[0].acc, "sharp"); // fa# via armure
  assert.equal(n.lanes[0].measures[1].notes[0].acc, null);
});

test("layoutScore : 6/8 = 3 temps par mesure", () => {
  const s = emptyScore(120);
  s.timeSig = [6, 8];
  s.lanes.push({
    instrument: "piano",
    notes: [
      { p: 60, s: 0, d: 1, v: 1 },
      { p: 62, s: 3, d: 1, v: 1 },
    ],
  });
  const n = layoutScore(s);
  assert.equal(n.lanes[0].measures.length, 2);
  assert.equal(n.lanes[0].measures[0].notes.length, 1);
  assert.equal(n.lanes[0].measures[1].notes.length, 1);
});

test("stepToPitch : mi4 = step 0 en do majeur, fa# en ré majeur", () => {
  assert.equal(stepToPitch(0, 0), 64); // mi4
  assert.equal(stepToPitch(1, 0), 65); // fa4 (1er interligne au-dessus de la ligne du bas)
  assert.equal(stepToPitch(1, 2), 66); // fa4 -> fa# (ré majeur)
});

test("insertNoteAt : pose une note et avance le curseur", () => {
  const s = emptyScore(120);
  s.lanes.push({ instrument: "piano", notes: [] });
  const r = insertNoteAt(s, { lane: 0, measure: 0, beat: 0 }, 0, 1, null);
  assert.equal(r.score.lanes[0].notes.length, 1);
  assert.equal(r.score.lanes[0].notes[0].p, 64);
  assert.deepEqual(r.cursor, { lane: 0, measure: 0, beat: 1 });
  // 4 noires remplissent la mesure -> mesure suivante
  let cur = r.cursor;
  let sc = r.score;
  for (let i = 0; i < 3; i++) {
    const r2 = insertNoteAt(sc, cur, 2, 1, null);
    sc = r2.score;
    cur = r2.cursor;
  }
  assert.equal(cur.measure, 1);
  assert.equal(cur.beat, 0);
  assert.equal(sc.lanes[0].notes.length, 4);
});

test("insertNoteAt : re-clic sur la même note la supprime", () => {
  const s = emptyScore(120);
  s.lanes.push({ instrument: "piano", notes: [] });
  const r = insertNoteAt(s, { lane: 0, measure: 0, beat: 0 }, 0, 1, null);
  const r2 = insertNoteAt(r.score, { lane: 0, measure: 0, beat: 0 }, 0, 1, null);
  assert.equal(r2.score.lanes[0].notes.length, 0);
});

test("insertNoteAt : altération explicite décale la hauteur", () => {
  const s = emptyScore(120);
  s.lanes.push({ instrument: "piano", notes: [] });
  const r = insertNoteAt(s, { lane: 0, measure: 0, beat: 0 }, 0, 1, "sharp");
  assert.equal(r.score.lanes[0].notes[0].p, 65); // mi4 -> mi#4 = fa4
  assert.equal(r.score.lanes[0].notes[0].acc, "sharp");
});

test("noteAt / removeNote / updateNote", () => {
  const s = emptyScore(120);
  s.lanes.push({ instrument: "piano", notes: [{ p: 64, s: 0, d: 1, v: 1 }] });
  const cur = { lane: 0, measure: 0, beat: 0 };
  assert.ok(noteAt(s, cur, 0)); // mi4 au step 0
  assert.equal(noteAt(s, cur, 2), null);
  const s2 = updateNote(s, 0, 0, 64, { d: 2, acc: "sharp" });
  assert.equal(s2.lanes[0].notes[0].d, 2);
  assert.equal(s2.lanes[0].notes[0].acc, "sharp");
  const s3 = removeNote(s, 0, 0, 64);
  assert.equal(s3.lanes[0].notes.length, 0);
});

test("accord : deux hauteurs au même temps coexistent", () => {
  const s = emptyScore(120);
  s.lanes.push({ instrument: "piano", notes: [] });
  const a = insertNoteAt(s, { lane: 0, measure: 0, beat: 0 }, 0, 1, null);
  const b = insertNoteAt(a.score, { lane: 0, measure: 0, beat: 0 }, 4, 1, null);
  assert.equal(b.score.lanes[0].notes.length, 2); // mi4 + si4 = accord
});
