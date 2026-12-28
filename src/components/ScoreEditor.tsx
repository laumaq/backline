// ---------------------------------------------------------------------------
// Éditeur de partition sur la portée : notation classique éditable.
// - notes positionnées proportionnellement au temps dans la mesure
//   (les accords s'alignent verticalement)
// - repos, notes pointées, beams (marges) pour croches/double-croches
// - portée percussion (1 ligne, têtes en x) pour la batterie
// - sélection de note (clic), curseur d'insertion, playhead, zoom
// Mise en page : src/lib/scoreNotation.ts (miroir Dart côté mobile).
// ---------------------------------------------------------------------------

"use client";

import { useEffect, useRef } from "react";
import {
  FIRST_MEASURE_PAD,
  beatsPerMeasure,
  hitNote,
  insertNoteAt,
  layoutScore,
  measureCount,
  removeNote,
  snapBeat,
  stepToPitch,
  type Cursor,
  type NotationNote,
} from "@/lib/scoreNotation";
import type { Accidental, ScoreData } from "@/lib/score";

const LINE_GAP = 10;
const STAFF_H = LINE_GAP * 4;
const MARGIN_L = 46;
const MARGIN_R = 12;
const MEASURE_MIN_W = 90;
const VM = 130; // marge verticale (place au-dessus/en-dessous des portées)
function effPerRow(sysWidth: number, override: number): number {
  return override > 0 ? override : Math.max(1, Math.floor(sysWidth / MEASURE_MIN_W));
}
const PAD_X = 8;

const SHARP_POS_TREBLE = [8, 5, 9, 6, 3, 7, 4];
const FLAT_POS_TREBLE = [4, 7, 3, 6, 2, 5, 1];
const SHARP_POS_BASS = [-6, -9, -5, -8, -11, -7, -10];
const FLAT_POS_BASS = [-10, -7, -11, -8, -12, -9, -6];

function stepY(step: number): number {
  return STAFF_H - step * (LINE_GAP / 2);
}

export interface NoteSelection {
  lane: number;
  s: number;
  p: number;
}

export default function ScoreEditor({
  score,
  cursor,
  dur,
  acc,
  rest,
  dot,
  erase,
  tie = false,
  slur = false,
  tuplet,
  dyn,
  selected,
  playhead,
  zoom = 1,
  width = 760,
  perRowOverride = 0,
  onChange,
  onCursor,
  onSelect,
  canvasRef,
}: {
  score: ScoreData;
  cursor: Cursor;
  dur: number;
  acc: Accidental | null;
  rest: boolean;
  dot: boolean;
  erase: boolean;
  tie?: boolean;
  slur?: boolean;
  tuplet?: number;
  dyn?: string;
  selected: NoteSelection | null;
  playhead: number | null; // position absolue en temps, ou null
  perRowOverride?: number; // nb de mesures par ligne (0 = auto)
  zoom?: number;
  width?: number;
  onChange: (s: ScoreData) => void;
  canvasRef?: React.RefObject<HTMLCanvasElement | null>;
  onCursor: (c: Cursor) => void;
  onSelect: (sel: NoteSelection | null) => void;
}) {
  const ref = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const cv = ref.current;
    if (cv) drawScore(cv, score, cursor, selected, playhead, width, zoom, perRowOverride);
  }, [score, cursor, selected, playhead, width, zoom]);

  const onPointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const cv = e.currentTarget;
    const rect = cv.getBoundingClientRect();
    const x = ((e.clientX - rect.left) * (cv.width / rect.width)) / zoom;
    const y = ((e.clientY - rect.top) * (cv.height / rect.height)) / zoom; // VM soustrait dans rowTop
    const n = layoutScore(score);
    const lanes = n.lanes.length;
    const measures0 = measureCount(score);
    const sysWidth0 = width - MARGIN_L - MARGIN_R;
    const perRow0 = effPerRow(sysWidth0, perRowOverride);
    const rowsAll = Math.max(1, Math.ceil(measures0 / perRow0));
    // même empilement que le rendu : lane li à VM+12 + li*rows*(STAFF_H+18)
    const lane = Math.min(
      Math.max(0, Math.floor((y - VM - 12) / (rowsAll * (STAFF_H + 18)))),
      Math.max(0, lanes - 1)
    );
    const laneTop = VM + 12 + lane * rowsAll * (STAFF_H + 18);
    const rowH = STAFF_H + 18;
    const row = Math.max(0, Math.floor((y - laneTop) / rowH));
    const rowTop = laneTop + row * rowH;
    const step = Math.max(-26, Math.min(34, Math.round((STAFF_H - (y - VM - rowTop)) / (LINE_GAP / 2))));
    const bpm = beatsPerMeasure(n.timeSig);
    const sysWidth = width - MARGIN_L - MARGIN_R;
    const perRow = effPerRow(sysWidth, perRowOverride);
    const measureW = sysWidth / perRow;
    const measures = measureCount(score);
    const rows = Math.max(1, Math.ceil(measures / perRow));
    if (row >= rows) return;
    const m0 = row * perRow;
    const mi = Math.max(0, Math.min(perRow - 1, Math.floor((x - MARGIN_L) / measureW)));
    const measure = m0 + mi;
    if (measure >= measures) return;
    // zone réservée de la 1re mesure (clé + armure + chiffrage) : pas de note ici
    const pad = lane === 0 && row === 0 && mi === 0 ? FIRST_MEASURE_PAD : PAD_X;
    if (lane === 0 && row === 0 && mi === 0 && x < MARGIN_L + FIRST_MEASURE_PAD) return;
    const beatRaw =
      ((x - MARGIN_L - mi * measureW - pad) / Math.max(20, measureW - pad - PAD_X)) * bpm;
    // aimantage sur la grille de la durée choisie (4 noires -> temps 0,1,2,3)
    const beat = snapBeat(beatRaw, dur, bpm, dot);
    const cur: Cursor = { lane, measure, beat };
    // note proche du clic (tolérance) -> sélection, sinon insertion
    const hit = hitNote(score, lane, measure, beatRaw, step, dur, dot);
    if (erase) {
      if (hit) {
        onSelect(null);
        onChange(removeNote(score, lane, hit.s, hit.p));
      }
      return; // mode gomme : jamais d'insertion
    }
    if (hit) {
      onSelect(
        selected && selected.lane === lane && Math.abs(selected.s - hit.s) < 1e-6 && selected.p === hit.p
          ? null
          : { lane, s: hit.s, p: hit.p }
      );
      return;
    }
    onSelect(null);
    const r = insertNoteAt(score, cur, step, dur, rest ? null : acc, { rest, dot, tie, slur, tuplet, dyn });
    onChange(r.score);
    onCursor(r.cursor);
  };

  const n = layoutScore(score);
  const measures = measureCount(score);
  const sysWidth = width - MARGIN_L - MARGIN_R;
  const perRow = effPerRow(sysWidth, perRowOverride);
  const rowsPerLane = Math.max(1, Math.ceil(measures / perRow));
  const height = Math.max(1, n.lanes.length) * rowsPerLane * (STAFF_H + 18) + 24 + 2 * VM;

  return (
    <div className="overflow-auto rounded-lg border dark:border-zinc-800 bg-[#161310]">
      <canvas
        ref={(el) => {
          ref.current = el;
          if (canvasRef) canvasRef.current = el;
        }}
        width={width * zoom}
        height={height * zoom}
        style={{ width: width * zoom, height: height * zoom }}
        className="block touch-none cursor-crosshair"
        onPointerDown={onPointerDown}
      />
    </div>
  );
}

function drawScore(
  cv: HTMLCanvasElement,
  score: ScoreData,
  cursor: Cursor,
  selected: NoteSelection | null,
  playhead: number | null,
  width: number,
  zoom: number,
  perRowOverride: number
) {
  const ctx = cv.getContext("2d");
  if (!ctx) return;
  const n = layoutScore(score);
  const measures = measureCount(score);
  const sysWidth = width - MARGIN_L - MARGIN_R;
  const perRow = effPerRow(sysWidth, perRowOverride);
  const measureW = sysWidth / perRow;
  const rows = Math.max(1, Math.ceil(measures / perRow));
  ctx.setTransform(zoom, 0, 0, zoom, 0, VM * zoom);
  ctx.clearRect(0, -VM, width, cv.height / zoom);
  ctx.fillStyle = "#161310"; // fond opaque (export PNG lisible)
  ctx.fillRect(0, -VM, width, cv.height / zoom + 2 * VM);
  ctx.strokeStyle = "#cfc6b8";
  ctx.fillStyle = "#cfc6b8";
  ctx.lineWidth = 1;

  const treble = n.clef === "treble";
  const sharpPos = treble ? SHARP_POS_TREBLE : SHARP_POS_BASS;
  const flatPos = treble ? FLAT_POS_TREBLE : FLAT_POS_BASS;
  const accPos = n.keySig > 0 ? sharpPos : flatPos;
  const accGlyph = n.keySig > 0 ? "♯" : "♭";
  const accCount = Math.abs(n.keySig);
  const bpm = beatsPerMeasure(n.timeSig);

  n.lanes.forEach((lane, li) => {
    for (let row = 0; row < rows; row++) {
      const rowTop = 12 + li * rows * (STAFF_H + 18) + row * (STAFF_H + 18);
      const m0 = row * perRow;
      const rowMeasures = lane.measures.slice(m0, m0 + perRow);
      if (rowMeasures.length === 0) continue;
      const x0 = MARGIN_L;
      const staffLines = lane.percu ? [LINE_GAP * 2] : [0, 1, 2, 3, 4];
      for (const l of staffLines) {
        ctx.beginPath();
        ctx.moveTo(x0, rowTop + l * LINE_GAP + 0.5);
        ctx.lineTo(x0 + rowMeasures.length * measureW, rowTop + l * LINE_GAP + 0.5);
        ctx.stroke();
      }
      if (!lane.percu) {
        ctx.font = `${STAFF_H + 6}px serif`;
        ctx.fillText(treble ? "𝄞" : "𝄢", x0 - 34, rowTop + STAFF_H + 4);
        ctx.font = "16px serif";
        for (let i = 0; i < accCount; i++) {
          ctx.fillText(accGlyph, x0 - 26 + i * 11, rowTop + stepY(accPos[i]) + 5);
        }
        if (li === 0 && row === 0) {
          ctx.font = "bold 16px serif";
          ctx.fillText(String(n.timeSig[0]), x0 + 26, rowTop + LINE_GAP * 1.6);
          ctx.fillText(String(n.timeSig[1]), x0 + 26, rowTop + LINE_GAP * 3.4);
        }
      } else {
        // clé percussion : rectangle + 2 barres
        ctx.strokeRect(x0 - 33, rowTop + LINE_GAP * 1.4, 8, LINE_GAP * 1.2);
        ctx.beginPath();
        ctx.moveTo(x0 - 28, rowTop + LINE_GAP * 1.2);
        ctx.lineTo(x0 - 28, rowTop + LINE_GAP * 2.8);
        ctx.stroke();
      }
      rowMeasures.forEach((m, mi) => {
        const mx = x0 + mi * measureW;
        ctx.beginPath();
        ctx.moveTo(mx + 0.5, rowTop);
        ctx.lineTo(mx + 0.5, rowTop + STAFF_H);
        ctx.stroke();
        if (mi === 0) {
          ctx.font = "9px sans-serif";
          ctx.fillText(String(m0 + mi + 1), mx + 3, rowTop - 4);
        }
        const pad = mi === 0 && li === 0 && row === 0 ? FIRST_MEASURE_PAD : PAD_X;
        // notes positionnées proportionnellement au temps dans la mesure
        const positions = m.notes.map((note) => ({
          note,
          x: mx + pad + (note.beat / m.beats) * (measureW - pad - PAD_X),
        }));
        const beamed = beamedSet(positions);
        for (const { note, x } of positions) {
          drawNote(ctx, x, rowTop, note, lane.percu, beamed.has(note));
          if (note.lyric) {
            ctx.font = "11px sans-serif";
            ctx.fillText(note.lyric, x - 8, rowTop + STAFF_H + 16);
          }
          if (note.dyn) {
            ctx.font = "italic bold 13px serif";
            ctx.fillText(note.dyn, x - 6, rowTop + STAFF_H + (note.lyric ? 30 : 16));
          }
        }
        drawBeams(ctx, positions, rowTop, m.beats);
        drawTiesAndTuplets(ctx, positions, rowTop);
      });
      const xEnd = x0 + rowMeasures.length * measureW;
      ctx.beginPath();
      ctx.moveTo(xEnd - 4.5, rowTop);
      ctx.lineTo(xEnd - 4.5, rowTop + STAFF_H);
      ctx.lineWidth = 3;
      ctx.stroke();
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(xEnd + 0.5, rowTop);
      ctx.lineTo(xEnd + 0.5, rowTop + STAFF_H);
      ctx.stroke();
    }
  });

  // note sélectionnée (contour rouge)
  if (selected) {
    const measure = Math.floor(selected.s / bpm);
    const row = Math.floor(measure / perRow);
    const mi = measure % perRow;
    const lane = n.lanes[selected.lane];
    if (lane) {
      const notes = lane.measures[measure]?.notes ?? [];
      const note = notes.find((nn) => stepToPitch(nn.step, n.keySig) === selected.p && !nn.rest);
      if (note) {
        const mx = MARGIN_L + mi * measureW;
        const rowTop = 12 + selected.lane * rows * (STAFF_H + 18) + row * (STAFF_H + 18);
        const pad = mi === 0 && selected.lane === 0 && row === 0 ? FIRST_MEASURE_PAD : PAD_X;
        const x = mx + pad + (note.beat / bpm) * (measureW - pad - PAD_X);
        ctx.strokeStyle = "#ff5544";
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.ellipse(x, rowTop + stepY(note.step), 8, 6.5, -0.35, 0, Math.PI * 2);
        ctx.stroke();
        ctx.lineWidth = 1;
      }
    }
  }

  // curseur d'insertion (ligne ambre)
  if (cursor.lane < n.lanes.length) {
    const row = Math.floor(cursor.measure / perRow);
    const mi = cursor.measure % perRow;
    const pad = cursor.lane === 0 && cursor.measure === 0 && mi === 0 ? FIRST_MEASURE_PAD : PAD_X;
    const cx = MARGIN_L + mi * measureW + pad + (cursor.beat / bpm) * (measureW - pad - PAD_X);
    const cy = 12 + cursor.lane * rows * (STAFF_H + 18) + row * (STAFF_H + 18);
    ctx.strokeStyle = "#FFB224";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(cx, cy - 6);
    ctx.lineTo(cx, cy + STAFF_H + 6);
    ctx.stroke();
    ctx.lineWidth = 1;
  }

  // playhead (lecture)
  if (playhead != null) {
    const measure = Math.floor(playhead / bpm);
    const beat = playhead - measure * bpm;
    const row = Math.floor(measure / perRow);
    const mi = measure % perRow;
    const pad = measure === 0 && mi === 0 ? FIRST_MEASURE_PAD : PAD_X; // le pad ne vaut que pour la 1re mesure (x identique sur toutes les portées)
    const cx = MARGIN_L + mi * measureW + pad + (beat / bpm) * (measureW - pad - PAD_X);
    for (let li = 0; li < n.lanes.length; li++) {
      const cy = 12 + li * rows * (STAFF_H + 18) + row * (STAFF_H + 18);
      ctx.strokeStyle = "rgba(255,178,36,0.55)";
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.moveTo(cx, cy - 6);
      ctx.lineTo(cx, cy + STAFF_H + 6);
      ctx.stroke();
    }
    ctx.lineWidth = 1;
  }
}

/** Ensemble des notes dont le crochet est remplacé par une barre (beam). */
function beamedSet(
  positions: { note: import("@/lib/scoreNotation").NotationNote; x: number }[]
): Set<import("@/lib/scoreNotation").NotationNote> {
  const flagged = positions.filter((p) => !p.note.rest && p.note.flags >= 1);
  const out = new Set<import("@/lib/scoreNotation").NotationNote>();
  for (const up of [true, false]) {
    const group = flagged.filter((p) => (p.note.step < 4) === up);
    if (group.length >= 2) group.forEach((p) => out.add(p.note));
  }
  return out;
}

/** Barres (beams) entre croches/double-croches consécutives d'une mesure. */
function drawBeams(
  ctx: CanvasRenderingContext2D,
  positions: { note: import("@/lib/scoreNotation").NotationNote; x: number }[],
  rowTop: number,
  _beats: number
) {
  const flagged = positions.filter((p) => !p.note.rest && p.note.flags >= 1);
  if (flagged.length < 2) return;
  // groupe par direction de hampe (step < 4 -> up)
  const up = flagged.filter((p) => p.note.step < 4);
  const down = flagged.filter((p) => p.note.step >= 4);
  for (const group of [up, down]) {
    if (group.length < 2) continue;
    const isUp = group === up;
    const stemX = (p: { x: number }) => (isUp ? p.x + 4.4 : p.x - 4.4);
    const stemY = (p: { note: import("@/lib/scoreNotation").NotationNote }) =>
      rowTop + stepY(p.note.step) + (isUp ? -1 - LINE_GAP * 3.5 : 1 + LINE_GAP * 3.5);
    const x1 = stemX(group[0]);
    const x2 = stemX(group[group.length - 1]);
    const y1 = stemY(group[0]);
    const y2 = stemY(group[group.length - 1]);
    ctx.strokeStyle = "#cfc6b8";
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.stroke();
    // 2e barre pour les double-croches
    const has16 = group.some((p) => p.note.flags >= 2);
    if (has16) {
      ctx.lineWidth = 3;
      ctx.beginPath();
      ctx.moveTo(x1, y1 + (isUp ? 6 : -6));
      ctx.lineTo(x2, y2 + (isUp ? 6 : -6));
      ctx.stroke();
    }
    ctx.lineWidth = 1;
  }
}

/** Arcs de liaison (tie/slur) + groupes de n-olets avec chiffre au-dessus. */
function drawTiesAndTuplets(
  ctx: CanvasRenderingContext2D,
  positions: { note: NotationNote; x: number }[],
  rowTop: number
) {
  const sorted = [...positions].sort((a, b) => a.note.beat - b.note.beat || a.note.step - b.note.step);
  const yOf = (n: NotationNote) => rowTop + stepY(n.step);
  const above = (n: NotationNote) => n.step >= 4;
  // liaisons : arc vers la note suivante
  for (let i = 0; i < sorted.length; i++) {
    const { note, x } = sorted[i];
    if (!note.tie && !note.slur) continue;
    const next = sorted[i + 1];
    if (!next) continue;
    const x1 = x + 5, y1 = yOf(note) + (above(note) ? -7 : 7);
    const x2 = next.x - 5, y2 = yOf(next.note) + (above(next.note) ? -7 : 7);
    const lift = note.slur ? 18 : 10;
    const my = (above(note) ? Math.min(y1, y2) - lift : Math.max(y1, y2) + lift);
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.quadraticCurveTo((x1 + x2) / 2, my, x2, y2);
    ctx.stroke();
  }
  // n-olets : groupe de notes consécutives avec la même valeur de tuplet
  let i = 0;
  while (i < sorted.length) {
    const t = sorted[i].note.tuplet;
    if (!t || sorted[i].note.rest) { i++; continue; }
    let j = i;
    while (j + 1 < sorted.length && sorted[j + 1].note.tuplet === t && !sorted[j + 1].note.rest) j++;
    if (j > i) {
      const x1 = sorted[i].x - 4, x2 = sorted[j].x + 4;
      const yTop = rowTop - 6;
      ctx.beginPath();
      ctx.moveTo(x1, yTop);
      ctx.quadraticCurveTo((x1 + x2) / 2, yTop - 12, x2, yTop);
      ctx.stroke();
      ctx.font = "bold 11px sans-serif";
      ctx.fillText(String(t), (x1 + x2) / 2 - 3, yTop - 6);
    }
    i = j + 1;
  }
}

function drawNote(
  ctx: CanvasRenderingContext2D,
  x: number,
  rowTop: number,
  note: import("@/lib/scoreNotation").NotationNote,
  percu: boolean,
  beamed: boolean
) {
  const y = rowTop + stepY(note.step);
  if (note.rest) {
    drawRest(ctx, x, rowTop, note.dur);
    return;
  }
  if (note.acc) {
    ctx.font = "14px serif";
    ctx.fillStyle = "#cfc6b8";
    ctx.fillText(note.acc === "sharp" ? "♯" : note.acc === "flat" ? "♭" : "♮", x - 10, y + 4);
  }
  if (!percu) {
    ctx.strokeStyle = "#cfc6b8";
    for (let s = -2; s >= note.step; s -= 2) {
      ctx.beginPath();
      ctx.moveTo(x - 7, rowTop + stepY(s));
      ctx.lineTo(x + 7, rowTop + stepY(s));
      ctx.stroke();
    }
    for (let s = 10; s <= note.step; s += 2) {
      ctx.beginPath();
      ctx.moveTo(x - 7, rowTop + stepY(s));
      ctx.lineTo(x + 7, rowTop + stepY(s));
      ctx.stroke();
    }
  }
  // tête de note (ellipse normale, ou croix en percussion)
  if (percu) {
    ctx.strokeStyle = "#FFB224";
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(x - 4.5, y - 3.5);
    ctx.lineTo(x + 4.5, y + 3.5);
    ctx.moveTo(x + 4.5, y - 3.5);
    ctx.lineTo(x - 4.5, y + 3.5);
    ctx.stroke();
    ctx.lineWidth = 1;
  } else {
    ctx.beginPath();
    ctx.ellipse(x, y, 4.6, 3.4, -0.35, 0, Math.PI * 2);
    if (note.hollow) {
      ctx.fillStyle = "#161310";
      ctx.fill();
      ctx.strokeStyle = "#cfc6b8";
      ctx.lineWidth = 1.6;
      ctx.stroke();
      ctx.lineWidth = 1;
    } else {
      ctx.fillStyle = "#FFB224";
      ctx.fill();
    }
  }
  // point (note pointée)
  if (note.dot) {
    ctx.beginPath();
    ctx.arc(x + 8, y, 1.6, 0, Math.PI * 2);
    ctx.fillStyle = "#FFB224";
    ctx.fill();
  }
  // hampe
  const up = note.step < 4;
  ctx.strokeStyle = "#cfc6b8";
  ctx.beginPath();
  if (up) {
    ctx.moveTo(x + 4.4, y - 1);
    ctx.lineTo(x + 4.4, y - LINE_GAP * 3.5);
  } else {
    ctx.moveTo(x - 4.4, y + 1);
    ctx.lineTo(x - 4.4, y + LINE_GAP * 3.5);
  }
  ctx.stroke();
  // crochet individuel seulement si la note n'est pas beamée
  if (!beamed && note.flags > 0) {
    ctx.fillStyle = "#cfc6b8";
    for (let f = 0; f < note.flags; f++) {
      const fy = up ? y - LINE_GAP * 3.5 + f * 6 : y + LINE_GAP * 3.5 - f * 6;
      ctx.beginPath();
      if (up) {
        ctx.moveTo(x + 4.4, fy);
        ctx.quadraticCurveTo(x + 12, fy + 3, x + 8, fy + 9);
        ctx.quadraticCurveTo(x + 6, fy + 5, x + 4.4, fy + 2);
      } else {
        ctx.moveTo(x - 4.4, fy);
        ctx.quadraticCurveTo(x - 12, fy - 3, x - 8, fy - 9);
        ctx.quadraticCurveTo(x - 6, fy - 5, x - 4.4, fy - 2);
      }
      ctx.fill();
    }
  }
}

/** Silences : formes simplifiées selon la durée. */
function drawRest(ctx: CanvasRenderingContext2D, x: number, rowTop: number, dur: number) {
  ctx.fillStyle = "#cfc6b8";
  ctx.strokeStyle = "#cfc6b8";
  if (dur >= 4) {
    // ronde : rectangle sous la 2e ligne (step 6)
    ctx.fillRect(x - 5, rowTop + stepY(6) + 1, 10, 4);
  } else if (dur >= 2) {
    // blanche : rectangle sur la 3e ligne (step 4)
    ctx.fillRect(x - 5, rowTop + stepY(4) - 4, 10, 4);
  } else if (dur >= 0.5) {
    // croche : zigzag
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(x + 2, rowTop + stepY(10));
    ctx.lineTo(x - 3, rowTop + stepY(7));
    ctx.lineTo(x + 4, rowTop + stepY(4));
    ctx.lineTo(x - 2, rowTop + stepY(1));
    ctx.stroke();
    ctx.lineWidth = 1;
  } else {
    // double croche : double barre oblique + point
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(x - 3, rowTop + stepY(9));
    ctx.lineTo(x + 3, rowTop + stepY(5));
    ctx.moveTo(x - 3, rowTop + stepY(5));
    ctx.lineTo(x + 3, rowTop + stepY(1));
    ctx.stroke();
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.arc(x + 5, rowTop + stepY(7), 1.5, 0, Math.PI * 2);
    ctx.fill();
  }
}
