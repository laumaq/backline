// ---------------------------------------------------------------------------
// Éditeur de partition sur la portée (pas de piano-roll) : clic sur la portée
// = poser/retirer une note à cette hauteur et cette position ; le curseur
// avance de la durée choisie. Mise en page : src/lib/scoreNotation.ts.
// ---------------------------------------------------------------------------

"use client";

import { useCallback, useEffect, useRef } from "react";
import {
  FIRST_MEASURE_PAD,
  beatsPerMeasure,
  insertNoteAt,
  layoutScore,
  measureCount,
  noteAt,
  type Cursor,
} from "@/lib/scoreNotation";
import type { Accidental, ScoreData } from "@/lib/score";
import { stepToPitch } from "@/lib/scoreNotation";

const LINE_GAP = 10;
const STAFF_H = LINE_GAP * 4;
const MARGIN_L = 46;
const MARGIN_R = 12;
const MEASURE_MIN_W = 90;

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
  selected,
  width = 760,
  onChange,
  onCursor,
  onSelect,
}: {
  score: ScoreData;
  cursor: Cursor;
  dur: number;
  acc: Accidental | null;
  selected: NoteSelection | null;
  width?: number;
  onChange: (s: ScoreData) => void;
  onCursor: (c: Cursor) => void;
  onSelect: (sel: NoteSelection | null) => void;
}) {
  const ref = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const cv = ref.current;
    if (cv) drawScore(cv, score, cursor, selected, width);
  }, [score, cursor, selected, width]);

  const onPointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const cv = e.currentTarget;
    const rect = cv.getBoundingClientRect();
    const sx = cv.width / rect.width;
    const sy = cv.height / rect.height;
    const x = (e.clientX - rect.left) * sx;
    const y = (e.clientY - rect.top) * sy;
    const sc = score;
    const d = dur;
    const a = acc;
    const n = layoutScore(sc);
    const treble = n.clef === "treble";
    const lanes = n.lanes.length;
    const lane = Math.min(
      Math.max(0, Math.floor((y - 12) / (STAFF_H + 34))),
      Math.max(0, lanes - 1)
    );
    const laneTop = 12 + lane * (STAFF_H + 34);
    const rowH = STAFF_H + 18;
    const row = Math.max(0, Math.floor((y - laneTop) / rowH));
    const rowTop = laneTop + row * rowH;
    // autorise le clic au-dessus/dessous de la portée (lignes supplémentaires)
    const step = Math.max(-12, Math.min(20, Math.round((STAFF_H - (y - rowTop)) / (LINE_GAP / 2))));
    const bpm = beatsPerMeasure(n.timeSig);
    const sysWidth = width - MARGIN_L - MARGIN_R;
    const perRow = Math.max(1, Math.floor(sysWidth / MEASURE_MIN_W));
    const measureW = sysWidth / perRow;
    const measures = measureCount(sc);
    const rows = Math.ceil(measures / perRow);
    if (row >= rows) return;
    const m0 = row * perRow;
    const mi = Math.max(0, Math.min(perRow - 1, Math.floor((x - MARGIN_L) / measureW)));
    const measure = m0 + mi;
    const beatRaw =
      ((x - MARGIN_L - mi * measureW - 8) / Math.max(20, measureW - 16)) * bpm;
    const beat = Math.max(0, Math.min(bpm, Math.round(beatRaw * 4) / 4));
    const cur: Cursor = { lane, measure, beat };
    // clic sur une note existante -> sélection (édition), sinon insertion
    const hit = noteAt(sc, cur, step);
    if (hit) {
      onSelect(
        selected && selected.lane === lane && Math.abs(selected.s - (measure * beatsPerMeasure(n.timeSig)) - beat) < 1e-6 && selected.p === hit.p
          ? null
          : { lane, s: measure * beatsPerMeasure(n.timeSig) + beat, p: hit.p }
      );
      return;
    }
    onSelect(null);
    const r = insertNoteAt(sc, cur, step, d, a);
    onChange(r.score);
    onCursor(r.cursor);
    void treble;
  };

  const n = layoutScore(score);
  const measures = measureCount(score);
  const sysWidth = width - MARGIN_L - MARGIN_R;
  const perRow = Math.max(1, Math.floor(sysWidth / MEASURE_MIN_W));
  const rowsPerLane = Math.max(1, Math.ceil(measures / perRow));
  const height =
    Math.max(1, n.lanes.length) * rowsPerLane * (STAFF_H + 18) + 24;

  return (
    <div className="overflow-x-auto rounded-lg border dark:border-zinc-800 bg-[#161310]">
      <canvas
        ref={ref}
        width={width}
        height={height}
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
  width: number
) {
  const ctx = cv.getContext("2d");
  if (!ctx) return;
  const n = layoutScore(score);
  const measures = measureCount(score);
  const sysWidth = width - MARGIN_L - MARGIN_R;
  const perRow = Math.max(1, Math.floor(sysWidth / MEASURE_MIN_W));
  const measureW = sysWidth / perRow;
  const rows = Math.max(1, Math.ceil(measures / perRow));
  cv.height = Math.max(1, n.lanes.length) * rows * (STAFF_H + 18) + 24;
  ctx.clearRect(0, 0, cv.width, cv.height);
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
      for (let l = 0; l < 5; l++) {
        ctx.beginPath();
        ctx.moveTo(x0, rowTop + l * LINE_GAP + 0.5);
        ctx.lineTo(x0 + rowMeasures.length * measureW, rowTop + l * LINE_GAP + 0.5);
        ctx.stroke();
      }
      // clé
      ctx.font = `${STAFF_H + 6}px serif`;
      ctx.fillText(treble ? "𝄞" : "𝄢", x0 - 34, rowTop + STAFF_H + 4);
      // armure
      ctx.font = "16px serif";
      for (let i = 0; i < accCount; i++) {
        ctx.fillText(accGlyph, x0 - 26 + i * 11, rowTop + stepY(accPos[i]) + 5);
      }
      // chiffrage (1ère mesure du 1er système)
      if (li === 0 && row === 0) {
        ctx.font = "bold 16px serif";
        ctx.fillText(String(n.timeSig[0]), x0 + 26, rowTop + LINE_GAP * 1.6);
        ctx.fillText(String(n.timeSig[1]), x0 + 26, rowTop + LINE_GAP * 3.4);
      }
      // mesures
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
        let nx = mx + 8 + (li === 0 && row === 0 && mi === 0 ? FIRST_MEASURE_PAD : 0);
        for (const note of m.notes) {
          drawNote(ctx, nx, rowTop, note.step, note.acc, note.hollow, note.flags);
          nx += Math.max(16, note.dur * 14);
        }
      });
      // barre finale de rangée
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

  // note sélectionnée (contour)
  if (selected) {
    const bpm2 = beatsPerMeasure(n.timeSig);
    const measure = Math.floor(selected.s / bpm2);
    const beat = selected.s - measure * bpm2;
    const row = Math.floor(measure / perRow);
    const mi = measure % perRow;
    const laneNotes = n.lanes[selected.lane]?.measures[measure]?.notes ?? [];
    const note = laneNotes.find((nn) => {
      const p = stepToPitch(nn.step, n.keySig);
      return p === selected.p;
    });
    if (note) {
      const mx = MARGIN_L + mi * measureW;
      const rowTop = 12 + selected.lane * rows * (STAFF_H + 18) + row * (STAFF_H + 18);
      let nx = mx + 8 + (selected.lane === 0 && row === 0 && mi === 0 ? FIRST_MEASURE_PAD : 0);
      for (const nn of laneNotes) {
        if (nn === note) break;
        nx += Math.max(16, nn.dur * 14);
      }
      void beat;
      ctx.strokeStyle = "#ff5544";
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.ellipse(nx, rowTop + stepY(note.step), 8, 6.5, -0.35, 0, Math.PI * 2);
      ctx.stroke();
      ctx.lineWidth = 1;
    }
  }

  // curseur d'insertion (ligne ambre)
  if (cursor.lane < n.lanes.length) {
    const row = Math.floor(cursor.measure / perRow);
    const mi = cursor.measure % perRow;
    const cx = MARGIN_L + mi * measureW + 8 + (cursor.measure === 0 ? FIRST_MEASURE_PAD : 0) * (mi === 0 ? 1 : 0) + (cursor.beat / bpm) * (measureW - 16);
    const cy = 12 + cursor.lane * rows * (STAFF_H + 18) + row * (STAFF_H + 18);
    ctx.strokeStyle = "#FFB224";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(cx, cy - 6);
    ctx.lineTo(cx, cy + STAFF_H + 6);
    ctx.stroke();
    ctx.lineWidth = 1;
  }
}

function drawNote(
  ctx: CanvasRenderingContext2D,
  x: number,
  rowTop: number,
  step: number,
  acc: "sharp" | "flat" | "natural" | null,
  hollow: boolean,
  flags: number
) {
  const y = rowTop + stepY(step);
  if (acc) {
    ctx.font = "14px serif";
    ctx.fillStyle = "#cfc6b8";
    ctx.fillText(acc === "sharp" ? "♯" : acc === "flat" ? "♭" : "♮", x - 10, y + 4);
  }
  ctx.strokeStyle = "#cfc6b8";
  for (let s = -2; s >= step; s -= 2) {
    ctx.beginPath();
    ctx.moveTo(x - 7, rowTop + stepY(s));
    ctx.lineTo(x + 7, rowTop + stepY(s));
    ctx.stroke();
  }
  for (let s = 10; s <= step; s += 2) {
    ctx.beginPath();
    ctx.moveTo(x - 7, rowTop + stepY(s));
    ctx.lineTo(x + 7, rowTop + stepY(s));
    ctx.stroke();
  }
  ctx.beginPath();
  ctx.ellipse(x, y, 4.6, 3.4, -0.35, 0, Math.PI * 2);
  if (hollow) {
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
  const up = step < 4;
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
  ctx.fillStyle = "#cfc6b8";
  for (let f = 0; f < flags; f++) {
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
