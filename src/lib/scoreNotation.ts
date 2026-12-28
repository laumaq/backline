// ---------------------------------------------------------------------------
// Mise en page de la notation musicale (pure, testable) — miroir de
// mobile/lib/core/score_notation.dart. Produit des "systems" (lignes de
// portée) avec mesures et notes positionnées en "steps" diatoniques
// (0 = ligne du bas de la portée en clé de sol : mi4).
// ---------------------------------------------------------------------------

import type { Accidental, ScoreData, ScoreLane, ScoreNote } from "./score";
import { effectiveBeats } from "./score.ts";

// pc (0=C..11=B) -> [index lettre diatonique 0..6, altération implicite]
const PC_TO_LETTER: [number, Accidental | null][] = [
  [0, null], [0, "sharp"], [1, null], [1, "sharp"], [2, null],
  [3, null], [3, "sharp"], [4, null], [4, "sharp"], [5, null],
  [5, "sharp"], [6, null],
];

// ordre des dièses / bémols dans l'armure
const SHARP_ORDER = [5, 0, 7, 2, 9, 4, 11]; // F C G D A E B (pc)
const FLAT_ORDER = [10, 3, 8, 1, 6, 11, 4]; // B E A D G C F (pc)

export interface KeySigInfo {
  sharps: number[]; // pc des notes diésées par l'armure
  flats: number[];
}

export function keySigInfo(keySig: number): KeySigInfo {
  const k = Math.max(-7, Math.min(7, keySig));
  return {
    sharps: k > 0 ? SHARP_ORDER.slice(0, k) : [],
    flats: k < 0 ? FLAT_ORDER.slice(0, -k) : [],
  };
}

/** Step diatonique absolu d'une hauteur MIDI (0 = do4). */
export function diatonicStep(pitch: number): number {
  const octave = Math.floor(pitch / 12) - 1;
  const pc = ((pitch % 12) + 12) % 12;
  const [letter] = PC_TO_LETTER[pc];
  return octave * 7 + letter; // do4 = octave 4, lettre 0 -> 28
}

/** Altération effective d'une note (explicite > armure). pc relatif à la clé. */
export function effectiveAccidental(
  note: ScoreNote,
  keySig: number
): Accidental | null {
  if (note.acc) return note.acc;
  const { sharps, flats } = keySigInfo(keySig);
  const pc = ((note.p % 12) + 12) % 12;
  if (sharps.includes(pc)) return "sharp";
  if (flats.includes(pc)) return "flat";
  return null;
}

/** Durée notée la plus proche (en temps) : 4,2,1,0.5,0.25. */
export function notationDuration(d: number): number {
  const options = [4, 2, 1, 0.5, 0.25];
  let best = options[0];
  for (const o of options) if (Math.abs(o - d) <= Math.abs(best - d)) best = o;
  return best;
}

export interface NotationNote {
  step: number; // position verticale (0 = ligne du bas, clé de sol)
  acc: Accidental | null;
  dur: number; // durée écrite (temps)
  eff: number; // durée effective (pointée x1.5)
  beat: number; // position dans la mesure (temps)
  hollow: boolean; // ronde/blanche = creuse
  flags: number; // 0, 1 (croche), 2 (double croche)
  rest: boolean; // silence
  dot: boolean; // pointée
  lyric?: string; // parole affichée sous la portée
  tie?: boolean; // liaison de prolongation
  slur?: boolean; // début de liaison d'expression
  tuplet?: number; // n-olet (3 = triolet...)
  dyn?: string; // nuance ppp..fff
}

export interface NotationMeasure {
  notes: NotationNote[]; // triées par départ
  beats: number; // durée de la mesure
}

export interface NotationLane {
  instrument: string;
  percu: boolean; // portée percussion (1 ligne, têtes en x)
  measures: NotationMeasure[];
}

export interface NotationData {
  clef: "treble" | "bass";
  keySig: number;
  timeSig: [number, number];
  lanes: NotationLane[];
}

/** Convertit une partition en notation (par mesure de timeSig). */
export function layoutScore(score: ScoreData): NotationData {
  const clef = score.clef ?? "treble";
  const keySig = score.keySig ?? 0;
  const timeSig = score.timeSig ?? [4, 4];
  const beatsPerMeasure = timeSig[0] * (4 / timeSig[1]);
  const lanes: NotationLane[] = score.lanes
    .map((lane: ScoreLane) => {
      const sorted = [...lane.notes].sort((a, b) => a.s - b.s);
      const measures: NotationMeasure[] = [];
      const totalBeats = Math.max(
        beatsPerMeasure,
        ...sorted.map((n) => n.s + effectiveBeats(n))
      );
      const count = Math.ceil(totalBeats / beatsPerMeasure);
      for (let m = 0; m < count; m++) {
        const start = m * beatsPerMeasure;
        const notes = sorted
          .filter((n) => n.s >= start - 1e-6 && n.s < start + beatsPerMeasure - 1e-6)
          .map((n) => {
            const eff = effectiveBeats(n);
            const dur = notationDuration(n.d);
            const percu = lane.instrument === "drums";
            return {
              step: n.rest ? 0 : percu ? 0 : diatonicStep(n.p) - 30, // relatif : 0 = mi4
              acc: n.rest ? null : effectiveAccidental(n, keySig),
              dur,
              eff,
              beat: n.s - start,
              hollow: dur >= 2,
              flags: dur === 0.5 ? 1 : dur === 0.25 ? 2 : 0,
              rest: !!n.rest,
              dot: !!n.dot,
              ...(n.lyric ? { lyric: n.lyric } : {}),
              ...(n.tie ? { tie: true } : {}),
              ...(n.slur ? { slur: true } : {}),
              ...(n.tuplet ? { tuplet: n.tuplet } : {}),
              ...(n.dyn ? { dyn: n.dyn } : {}),
            };
          });
        measures.push({ notes, beats: beatsPerMeasure });
      }
      return { instrument: lane.instrument, percu: lane.instrument === "drums", measures };
    });
  return { clef, keySig, timeSig, lanes };
}

// ---------------------------------------------------------------------------
// Édition sur la portée : insertion d'une note à une position de curseur.
// ---------------------------------------------------------------------------

/** Hauteur MIDI correspondant à un step de portée (armure appliquée). */
export function stepToPitch(step: number, keySig: number): number {
  const abs = 30 + step; // step 0 = mi4 (diatonicStep(64)=30)
  const octave = Math.floor(abs / 7);
  const letter = abs % 7;
  const letterPc = [0, 2, 4, 5, 7, 9, 11][letter];
  let pitch = (octave + 1) * 12 + letterPc;
  const { sharps, flats } = keySigInfo(keySig);
  if (sharps.includes(letterPc)) pitch += 1;
  if (flats.includes(letterPc)) pitch -= 1;
  return pitch;
}

/** Inverse de stepToPitch : hauteur -> step diatonique (altération ignorée, arrondi au plus proche). */
export function pitchToStep(pitch: number, keySig: number): number {
  const { sharps, flats } = keySigInfo(keySig);
  let best = 0;
  let bestDist = Infinity;
  for (let step = -30; step <= 34; step++) {
    const abs = 30 + step;
    const octave = Math.floor(abs / 7);
    const letter = abs % 7;
    const letterPc = [0, 2, 4, 5, 7, 9, 11][letter];
    let p = (octave + 1) * 12 + letterPc;
    if (sharps.includes(letterPc)) p += 1;
    if (flats.includes(letterPc)) p -= 1;
    const d = Math.abs(p - pitch);
    if (d < bestDist) {
      bestDist = d;
      best = step;
    }
  }
  return best;
}

export function beatsPerMeasure(timeSig: [number, number]): number {
  return timeSig[0] * (4 / timeSig[1]);
}

export interface Cursor {
  lane: number;
  measure: number;
  beat: number; // position dans la mesure (temps)
}

/** Nombre de mesures nécessaires pour contenir le curseur. */
export function measureCount(score: ScoreData): number {
  const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
  let max = bpm;
  for (const l of score.lanes)
    for (const n of l.notes) max = Math.max(max, n.s + effectiveBeats(n));
  return Math.max(1, Math.ceil(max / bpm));
}

/**
 * Insère (ou retire, si une note identique existe) à la position du curseur.
 * Retourne le nouveau score et le nouveau curseur (avancé de `dur`).
 */
export function insertNoteAt(
  score: ScoreData,
  cursor: Cursor,
  step: number,
  dur: number,
  acc: Accidental | null,
  opts: { rest?: boolean; dot?: boolean; tie?: boolean; slur?: boolean; tuplet?: number; dyn?: string } = {}
): { score: ScoreData; cursor: Cursor } {
  const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
  const s = cursor.measure * bpm + cursor.beat;
  const p = stepToPitch(step, score.keySig ?? 0);
  if (acc === "sharp") {
    // force l'altération : ajuste la hauteur en conséquence
  }
  const lanes = score.lanes.map((l) => ({ ...l, notes: [...l.notes] }));
  const lane = lanes[cursor.lane];
  if (!lane) return { score, cursor };
  const rest = !!opts.rest;
  // hauteur effectivement stockée (l'altération décale p)
  const pStored = acc === "sharp" ? p + 1 : acc === "flat" ? p - 1 : p;
  const i = lane.notes.findIndex(
    (n) => Math.abs(n.s - s) < 1e-6 && n.p === pStored && !!n.rest === rest
  );
  if (i >= 0) {
    lane.notes.splice(i, 1); // re-clic = suppression
  } else {
    let pitch = p;
    if (acc === "sharp") pitch += 1;
    if (acc === "flat") pitch -= 1;
    lane.notes.push({
      p: pitch,
      s,
      d: dur,
      v: 0.9,
      ...(acc ? { acc } : {}),
      ...(rest ? { rest: true } : {}),
      ...(opts.dot ? { dot: true } : {}),
      ...(opts.tie ? { tie: true } : {}),
      ...(opts.slur ? { slur: true } : {}),
      ...(opts.tuplet ? { tuplet: opts.tuplet } : {}),
      ...(opts.dyn ? { dyn: opts.dyn } : {}),
    });
    lane.notes.sort((a, b) => a.s - b.s || a.p - b.p);
  }
  let beat = cursor.beat + effectiveBeats({ p, s, d: dur, v: 0.9, ...(opts.dot ? { dot: true } : {}), ...(opts.tuplet ? { tuplet: opts.tuplet } : {}) });
  let measure = cursor.measure;
  while (beat >= bpm - 1e-9) {
    beat -= bpm;
    measure += 1;
  }
  return { score: { ...score, lanes, perRow: score.perRow }, cursor: { lane: cursor.lane, measure, beat } };
}

/**
 * Aimante un temps libre sur la grille de la durée choisie :
 * ex. 4/4 avec des noires (dur=1) -> 0, 1, 2, 3 ; croches -> 0, 0.5, 1...
 * La note doit tenir dans la mesure : on clamp entre 0 et bpm - durEff.
 */
export function snapBeat(beatRaw: number, dur: number, bpm: number, dot = false): number {
  const durEff = dur * (dot ? 1.5 : 1);
  const maxBeat = Math.max(0, bpm - durEff);
  const snapped = Math.round(beatRaw / durEff) * durEff;
  return Math.max(0, Math.min(maxBeat, snapped));
}

/**
 * Note la plus proche d'un clic (même mesure), avec tolérance :
 * - en x : à moins de la moitié de la durée (min 1/4 de temps)
 * - en hauteur : à moins d'un 1/2 ton (step +-1) -> permet de viser une note d'un accord
 * Retourne { s, p } (position absolue et hauteur) ou null.
 */
export function hitNote(
  score: ScoreData,
  lane: number,
  measure: number,
  beatRaw: number,
  stepRaw: number,
  dur: number,
  dot = false
): { s: number; p: number } | null {
  const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
  const l = score.lanes[lane];
  if (!l) return null;
  const durEff = dur * (dot ? 1.5 : 1);
  const sTarget = measure * bpm + beatRaw;
  let best: { s: number; p: number } | null = null;
  let bestDist = Infinity;
  for (const n of l.notes) {
    const step = n.rest ? 0 : pitchToStep(n.p, score.keySig ?? 0);
    if (Math.abs(step - stepRaw) > 1) continue;
    // tolérance stricte : la moitié gauche de l'espace entre deux temps
    // appartient à la note (sélection), la moitié droite insère à droite
    const tol = Math.max(Math.min(durEff, effectiveBeats(n)) / 2, 0.25);
    const dist = Math.abs(n.s - sTarget);
    if (dist < tol && dist < bestDist) {
      bestDist = dist;
      best = { s: n.s, p: n.p };
    }
  }
  return best;
}

/**
 * Colle une copie d'une note existante à la position du curseur,
 * puis avance le curseur de sa durée effective.
 */
export function pasteNoteAt(
  score: ScoreData,
  cursor: Cursor,
  note: ScoreNote
): { score: ScoreData; cursor: Cursor } {
  const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
  const s = cursor.measure * bpm + cursor.beat;
  const lanes = score.lanes.map((l) => ({ ...l, notes: [...l.notes] }));
  const lane = lanes[cursor.lane];
  if (!lane) return { score, cursor };
  lane.notes.push({
    p: note.p,
    s,
    d: note.d,
    v: note.v,
    ...(note.acc ? { acc: note.acc } : {}),
    ...(note.rest ? { rest: true } : {}),
    ...(note.dot ? { dot: true } : {}),
    ...(note.lyric ? { lyric: note.lyric } : {}),
    ...(note.tie ? { tie: true } : {}),
    ...(note.slur ? { slur: true } : {}),
    ...(note.tuplet ? { tuplet: note.tuplet } : {}),
    ...(note.dyn ? { dyn: note.dyn } : {}),
  });
  lane.notes.sort((a, b) => a.s - b.s || a.p - b.p);
  let beat = cursor.beat + effectiveBeats(note as ScoreNote);
  let measure = cursor.measure;
  while (beat >= bpm - 1e-9) {
    beat -= bpm;
    measure += 1;
  }
  return { score: { ...score, lanes, perRow: score.perRow }, cursor: { lane: cursor.lane, measure, beat } };
}

/** Note exacte à une position (mesure, temps, step), ou null. */
export function noteAt(
  score: ScoreData,
  cursor: Cursor,
  step: number
): ScoreNote | null {
  const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
  const s = cursor.measure * bpm + cursor.beat;
  const p = stepToPitch(step, score.keySig ?? 0);
  const lane = score.lanes[cursor.lane];
  if (!lane) return null;
  for (const n of lane.notes) {
    // match si hauteur diatonique = step (l'altération n'est que l'affichage/son)
    if (Math.abs(n.s - s) < 1e-6 && Math.abs(n.p - p) <= 1 && !n.rest) return n;
  }
  return null;
}

/** Supprime une note identifiée par (lane, s, p). */
export function removeNote(
  score: ScoreData,
  lane: number,
  s: number,
  p: number
): ScoreData {
  const lanes = score.lanes.map((l) => ({ ...l, notes: [...l.notes] }));
  const l = lanes[lane];
  if (!l) return score;
  l.notes = l.notes.filter((n) => !(Math.abs(n.s - s) < 1e-6 && n.p === p));
  return { ...score, lanes };
}

/** Modifie durée/altération d'une note existante. */
export function updateNote(
  score: ScoreData,
  lane: number,
  s: number,
  p: number,
  patch: { d?: number; acc?: Accidental | null; p?: number; lyric?: string | null; tie?: boolean; slur?: boolean; tuplet?: number | null; dyn?: string | null; dot?: boolean; rest?: boolean }
): ScoreData {
  const lanes = score.lanes.map((l) => ({ ...l, notes: [...l.notes] }));
  const l = lanes[lane];
  if (!l) return score;
  for (const n of l.notes) {
    if (Math.abs(n.s - s) < 1e-6 && n.p === p) {
      if (patch.d !== undefined) n.d = patch.d;
      if (patch.acc !== undefined) n.acc = patch.acc ?? undefined;
      if (patch.p !== undefined) n.p = patch.p;
      if (patch.lyric !== undefined) n.lyric = patch.lyric ?? undefined;
      if (patch.tie !== undefined) n.tie = patch.tie || undefined;
      if (patch.slur !== undefined) n.slur = patch.slur || undefined;
      if (patch.tuplet !== undefined) n.tuplet = patch.tuplet ?? undefined;
      if (patch.dyn !== undefined) n.dyn = patch.dyn ?? undefined;
      if (patch.dot !== undefined) n.dot = patch.dot || undefined;
      if (patch.rest !== undefined) n.rest = patch.rest || undefined;
    }
  }
  return { ...score, lanes };
}

/** Décalage horizontal des notes dans la toute première mesure (clé+armure+chiffrage). */
export const FIRST_MEASURE_PAD = 44;
