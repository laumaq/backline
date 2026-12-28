// ---------------------------------------------------------------------------
// Export MIDI (SMF format 1) d'un ScoreData — pur, testable.
// Une piste (MTrk) par lane ; tempo + signature en tête de la 1re piste ;
// batterie (lane 'drums') sur le canal 10 (index 9), notes 36/38/42/46.
// ---------------------------------------------------------------------------

import type { Instrument, ScoreData } from "./score";
import { effectiveBeats } from "./score.ts";

const PPQ = 480;

/** Programme General MIDI par instrument. */
export function gmProgram(instrument: Instrument): number {
  switch (instrument) {
    case "piano": return 0;
    case "guitar_clean": return 25; // steel guitar
    case "guitar_drive": return 29; // overdriven guitar
    case "guitar_disto": return 30; // distortion guitar
    case "bass": return 33; // electric bass (finger)
    case "drums": return 0; // canal 10 spécial
  }
}

function varlen(value: number): number[] {
  let v = Math.max(0, Math.floor(value));
  const bytes = [v & 0x7f];
  v >>= 7;
  while (v > 0) {
    bytes.unshift((v & 0x7f) | 0x80);
    v >>= 7;
  }
  return bytes;
}

function u32(v: number): number[] {
  return [(v >>> 24) & 0xff, (v >>> 16) & 0xff, (v >>> 8) & 0xff, v & 0xff];
}

function u16(v: number): number[] {
  return [(v >>> 8) & 0xff, v & 0xff];
}

function str(s: string): number[] {
  const b = Array.from(new TextEncoder().encode(s));
  return [...varlen(b.length), ...b];
}

/** Construit un fichier MIDI (format 1) à partir du score. */
export function scoreToMidi(score: ScoreData): Uint8Array {
  const tracks: number[][] = [];

  const lanes = score.lanes.length > 0 ? score.lanes : [{ instrument: "piano" as Instrument, notes: [] }];
  lanes.forEach((lane, li) => {
    const events: { tick: number; data: number[] }[] = [];
    // canaux 0-8 puis 10-15 : le 9 est réservé à la batterie
    let channel = lane.instrument === "drums" ? 9 : li < 9 ? li : (li + 1) % 16;
    // program change en tick 0
    events.push({ tick: 0, data: [0xc0 | channel, gmProgram(lane.instrument) & 0x7f] });
    if (li === 0) {
      const micro = Math.round(60000000 / Math.max(30, Math.min(300, score.tempo)));
      events.push({ tick: 0, data: [0xff, 0x51, 0x03, (micro >> 16) & 0xff, (micro >> 8) & 0xff, micro & 0xff] });
      const [n, d] = score.timeSig ?? [4, 4];
      const dd = Math.round(Math.log2(d));
      events.push({ tick: 0, data: [0xff, 0x58, 0x04, n & 0xff, dd & 0xff, 24, 8] });
    }
    for (const note of lane.notes) {
      if (note.rest) continue;
      const on = Math.round(note.s * PPQ);
      const off = Math.round((note.s + effectiveBeats(note)) * PPQ);
      const vel = Math.max(1, Math.min(127, Math.round(note.v * 127)));
      const p = Math.max(0, Math.min(127, note.p));
      events.push({ tick: on, data: [0x90 | channel, p, vel] });
      events.push({ tick: Math.max(on + 1, off), data: [0x80 | channel, p, 0] });
    }
    events.sort((a, b) => a.tick - b.tick || a.data[0] - b.data[0]);
    // encodage delta-time
    const trk: number[] = [];
    let last = 0;
    for (const e of events) {
      trk.push(...varlen(e.tick - last), ...e.data);
      last = e.tick;
    }
    trk.push(...varlen(0), 0xff, 0x2f, 0x00); // end of track
    tracks.push([...u32(trk.length), ...trk]);
  });

  const header = [
    0x4d, 0x54, 0x68, 0x64, // MThd
    ...u32(6),
    ...u16(1), // format 1
    ...u16(Math.max(1, tracks.length)),
    ...u16(PPQ),
  ];
  const body: number[] = [];
  for (const t of tracks) {
    body.push(0x4d, 0x54, 0x72, 0x6b, ...t); // MTrk
  }
  return new Uint8Array([...header, ...body]);
}
