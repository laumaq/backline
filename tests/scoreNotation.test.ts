import test from "node:test";
import assert from "node:assert/strict";
import {
  diatonicStep,
  effectiveAccidental,
  hitNote,
  insertNoteAt,
  keySigInfo,
  layoutScore,
  noteAt,
  notationDuration,
  pasteNoteAt,
  removeNote,
  snapBeat,
  stepToPitch,
  updateNote,
} from "../src/lib/scoreNotation.ts";
import { dynVelocity, effectiveBeats, emptyScore, type ScoreData } from "../src/lib/score.ts";
import { scoreToMidi } from "../src/lib/midi.ts";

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

test("snapBeat : 4/4 avec des noires -> temps entiers 0..3", () => {
  assert.equal(snapBeat(0.2, 1, 4), 0);
  assert.equal(snapBeat(0.6, 1, 4), 1);
  assert.equal(snapBeat(2.49, 1, 4), 2);
  assert.equal(snapBeat(3.9, 1, 4), 3); // clamp : la note tient dans la mesure
});

test("snapBeat : croches -> demi-temps, ronde -> 0", () => {
  assert.equal(snapBeat(0.3, 0.5, 4), 0.5);
  assert.equal(snapBeat(3.9, 4, 4), 0); // ronde = mesure entière
  assert.equal(snapBeat(1.2, 1, 4, true), 1.5); // pointée : grille x1.5
});

test("hitNote : tolérance autour du clic, sélection d'une note d'accord", () => {
  const s = emptyScore(120);
  s.lanes.push({
    instrument: "piano",
    notes: [
      { p: 64, s: 0, d: 1, v: 1 }, // mi4
      { p: 71, s: 0, d: 1, v: 1 }, // si4 (accord)
      { p: 67, s: 2, d: 1, v: 1 }, // sol4 au temps 2
    ],
  });
  // clic à peine à côté de la sol4 (temps 2.2), hauteur voisine -> la trouve
  const h = hitNote(s, 0, 0, 2.2, pitchStepOf(67), 1);
  assert.ok(h);
  assert.equal(h.p, 67);
  // clic sur l'accord : step proche de mi4 -> mi4, step proche de si4 -> si4
  const a = hitNote(s, 0, 0, 0.1, 0, 1);
  assert.equal(a?.p, 64);
  const b = hitNote(s, 0, 0, 0.1, 4, 1); // si4 = step 4
  assert.equal(b?.p, 71);
  // trop loin -> rien
  assert.equal(hitNote(s, 0, 0, 1.0, pitchStepOf(67), 1), null);
  // moitié droite de l'intervalle entre deux temps -> pas de hit (insertion à droite)
  assert.equal(hitNote(s, 0, 0, 2.5, pitchStepOf(67), 1), null);
});

function pitchStepOf(p: number): number {
  // step diatonique de la hauteur p en do majeur (mi4=64 -> 0)
  return [60, 62, 64, 65, 67, 69, 71].indexOf(p) >= 0
    ? [ -2, -1, 0, 1, 2, 3, 4 ][[60, 62, 64, 65, 67, 69, 71].indexOf(p)]
    : 0;
}

test("pasteNoteAt : colle une copie au curseur et avance", () => {
  const s = emptyScore(120);
  s.lanes.push({ instrument: "piano", notes: [{ p: 64, s: 0, d: 1, v: 0.9, acc: "sharp", dot: true }] });
  const r = pasteNoteAt(s, { lane: 0, measure: 0, beat: 2 }, s.lanes[0].notes[0]);
  const notes = r.score.lanes[0].notes;
  assert.equal(notes.length, 2);
  assert.equal(notes[1].s, 2);
  assert.equal(notes[1].p, 64);
  assert.equal(notes[1].acc, "sharp");
  assert.equal(notes[1].dot, true);
  assert.equal(r.cursor.beat, 3.5); // 2 + 1.5 (pointée)
});

test("midi : scoreToMidi produit un SMF format 1 valide", () => {
  const s = emptyScore(120);
  s.lanes.push({
    instrument: "piano",
    notes: [
      { p: 64, s: 0, d: 1, v: 1 },
      { p: 67, s: 1, d: 1, v: 1, lyric: "do" },
    ],
  });
  s.lanes.push({ instrument: "drums", notes: [{ p: 36, s: 0, d: 0.5, v: 1 }] });
  const midi = scoreToMidi(s);
  const head = String.fromCharCode(...midi.slice(0, 4));
  assert.equal(head, "MThd");
  const nTracks = (midi[10] << 8) | midi[11];
  assert.equal(nTracks, 2);
  assert.equal((midi[12] << 8) | midi[13], 480); // PPQ
  // chaque piste commence par MTrk
  const txt = String.fromCharCode(...midi);
  assert.equal(txt.split("MTrk").length - 1, 2);
  // note on du piano (canal 0) présente, batterie sur canal 9 (0x99)
  assert.ok(midi.includes(0x90) && midi.includes(0x99));
});

test("effectiveBeats : triolet = 2/3 de la durée, nuance via dynVelocity", () => {
  const n = { p: 64, s: 0, d: 1, v: 1, tuplet: 3 };
  assert.ok(Math.abs(effectiveBeats(n) - 2 / 3) < 1e-9);
  assert.equal(effectiveBeats({ p: 64, s: 0, d: 1, v: 1 }), 1);
  assert.equal(dynVelocity("p"), 0.6);
  assert.equal(dynVelocity("fff"), 1.08);
  assert.equal(dynVelocity(undefined), 1);
});

test("layoutScore propage tie/slur/tuplet/dyn + updateNote les modifie", () => {
  const s = emptyScore(120);
  s.lanes.push({
    instrument: "piano",
    notes: [
      { p: 64, s: 0, d: 1, v: 1, tie: true, slur: true, tuplet: 3, dyn: "f" },
      { p: 64, s: 2 / 3, d: 1, v: 1, tuplet: 3 },
    ],
  });
  const n = layoutScore(s);
  const m0 = n.lanes[0].measures[0].notes;
  assert.equal(m0[0].tie, true);
  assert.equal(m0[0].slur, true);
  assert.equal(m0[0].tuplet, 3);
  assert.equal(m0[0].dyn, "f");
  const s2 = updateNote(s, 0, 0, 64, { tuplet: null, dyn: "p", tie: false });
  const n2 = s2.lanes[0].notes[0];
  assert.equal(n2.tuplet, undefined);
  assert.equal(n2.dyn, "p");
  assert.equal(n2.tie, undefined);
});
