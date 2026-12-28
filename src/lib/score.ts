// ---------------------------------------------------------------------------
// Partitions écrites (piano-roll) : modèle JSON partagé web/mobile + synthèse
// PCM hors-ligne (mêmes algorithmes que mobile/lib/core/score_synth.dart).
// Une partition = { version, tempo, lanes: [{ instrument, notes }] }.
// Note : p = hauteur MIDI, s = départ en temps, d = durée en temps, v = vélocité.
// ---------------------------------------------------------------------------

export const INSTRUMENTS = [
  "piano",
  "guitar_clean",
  "guitar_drive",
  "guitar_disto",
  "bass",
  "drums",
] as const;
export type Instrument = (typeof INSTRUMENTS)[number];

export type Accidental = "sharp" | "flat" | "natural";
export interface ScoreNote {
  p: number; // hauteur MIDI (batterie : 36=kick, 38=snare, 42=hat, 46=open hat)
  s: number; // départ en temps
  d: number; // durée écrite en temps (sans le point)
  v: number; // vélocité 0..1
  acc?: Accidental; // altération explicite (sinon résolue via l'armure)
  rest?: boolean; // true = silence (p ignoré)
  dot?: boolean; // true = note pointée (durée effective x1.5)
  lyric?: string; // parole associée à la note (affichée sous la portée)
  tie?: boolean; // liaison de prolongation vers la note suivante (même hauteur)
  slur?: boolean; // début de liaison d'expression (arc jusqu'à la note suivante)
  tuplet?: number; // n-olet : 3 = triolet, 5 = quintolet... (groupe = notes consécutives même valeur)
  dyn?: string; // nuance : ppp pp p mp mf f ff fff
}

/** Durée effective en temps (pointée x1.5). */
export function effectiveBeats(n: ScoreNote): number {
  // n-olet (triolet=3, quintolet=5...) : le groupe occupe 2 unités au lieu de n
  const tuplet = n.tuplet && n.tuplet >= 2 ? (2 / n.tuplet) : 1;
  return n.d * (n.dot ? 1.5 : 1) * tuplet;
}

/** Facteur de vélocité d'une nuance (ppp..fff). */
export function dynVelocity(dyn: string | undefined): number {
  switch (dyn) {
    case "ppp": return 0.3;
    case "pp": return 0.45;
    case "p": return 0.6;
    case "mp": return 0.72;
    case "mf": return 0.82;
    case "f": return 0.92;
    case "ff": return 1.0;
    case "fff": return 1.08;
    default: return 1;
  }
}
export interface ScoreLane {
  instrument: Instrument;
  notes: ScoreNote[];
}
export interface ScoreData {
  version: 1;
  tempo: number; // BPM
  lanes: ScoreLane[];
  // Notation (optionnels, défaut : clé de sol, do majeur, 4/4)
  clef?: "treble" | "bass";
  keySig?: number; // -7 (7 bémols) .. +7 (7 dièses)
  timeSig?: [number, number]; // ex. [4, 4], [6, 8]
  perRow?: number; // nb de mesures par ligne (0/undefined = auto selon la largeur)
}

export function emptyScore(tempo = 120): ScoreData {
  return { version: 1, tempo, lanes: [] };
}

export function midiToFreq(p: number): number {
  return 440 * Math.pow(2, (p - 69) / 12);
}

/** PRNG déterministe (mêmes samples d'une exécution à l'autre, tests inclus). */
function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Durée totale de la partition en temps (min 4). */
export function scoreDurationBeats(score: ScoreData): number {
  let max = 4;
  for (const lane of score.lanes) {
    for (const n of lane.notes) max = Math.max(max, n.s + effectiveBeats(n));
  }
  return max;
}

function addPiano(out: Float32Array, sr: number, start: number, dur: number, vel: number, freq: number): void {
  const i0 = Math.floor(start * sr);
  const len = Math.min(out.length - i0, Math.ceil((dur + 2.5) * sr));
  const harmonics = [1, 0.4, 0.2, 0.1, 0.05];
  for (let i = 0; i < len; i++) {
    const t = i / sr;
    const env = Math.min(1, t / 0.005) * Math.exp(-2.8 * t);
    let s = 0;
    for (let k = 0; k < harmonics.length; k++) {
      s += harmonics[k] * Math.sin(2 * Math.PI * freq * (k + 1) * t);
    }
    out[i0 + i] += s * env * vel * 0.5;
  }
}

function addBass(out: Float32Array, sr: number, start: number, dur: number, vel: number, freq: number): void {
  const i0 = Math.floor(start * sr);
  const len = Math.min(out.length - i0, Math.ceil((dur + 1.2) * sr));
  for (let i = 0; i < len; i++) {
    const t = i / sr;
    const env = Math.min(1, t / 0.008) * Math.exp(-2.0 * t) * Math.min(1, (dur - t) / 0.02 + 1);
    out[i0 + i] += (Math.sin(2 * Math.PI * freq * t) + 0.35 * Math.sin(2 * Math.PI * freq * 2 * t)) * env * vel * 0.6;
  }
}

/** Guitare : Karplus-Strong + (optionnel) waveshaper tanh pour drive/disto. */
function addGuitar(out: Float32Array, sr: number, start: number, dur: number, vel: number, freq: number, drive: number): void {
  const i0 = Math.floor(start * sr);
  const len = Math.min(out.length - i0, Math.ceil((dur + 2.0) * sr));
  const n = Math.max(2, Math.round(sr / freq));
  const rand = mulberry32(0x9e3779b9 ^ Math.round(freq * 1000) ^ Math.round(dur * 100));
  const ring = new Float32Array(n + 1);
  for (let i = 0; i <= n; i++) ring[i] = rand() * 2 - 1;
  const damp = drive > 1 ? 0.994 : 0.996;
  for (let i = 0; i < len; i++) {
    const idx = i % (n + 1);
    const prev = ring[idx];
    const next = ring[(idx + 1) % (n + 1)];
    let y = damp * 0.5 * (prev + next);
    if (drive > 1) y = Math.tanh(drive * y);
    ring[idx] = y;
    const t = i / sr;
    const env = Math.min(1, t / 0.004) * Math.exp(-0.6 * t) * Math.min(1, (dur + 2 - t) / 0.05 + 1);
    out[i0 + i] += y * env * vel * 0.7;
  }
}

function addDrum(out: Float32Array, sr: number, start: number, pitch: number, vel: number): void {
  const i0 = Math.floor(start * sr);
  if (pitch === 36 || pitch === 35) {
    // kick : sinus à fréquence glissante 150 -> 50 Hz
    const len = Math.min(out.length - i0, Math.ceil(0.5 * sr));
    let phase = 0;
    for (let i = 0; i < len; i++) {
      const t = i / sr;
      const f = 50 + 100 * Math.exp(-t * 30);
      phase += 2 * Math.PI * f / sr;
      out[i0 + i] += Math.sin(phase) * Math.exp(-t * 9) * vel * 0.9;
    }
  } else if (pitch === 38 || pitch === 40) {
    // caisse claire : bruit + timbale 190 Hz
    const len = Math.min(out.length - i0, Math.ceil(0.35 * sr));
    const rand = mulberry32(0x51ed ^ pitch);
    for (let i = 0; i < len; i++) {
      const t = i / sr;
      out[i0 + i] += (rand() * 2 - 1) * Math.exp(-t * 14) * 0.6 * vel
        + Math.sin(2 * Math.PI * 190 * t) * Math.exp(-t * 12) * 0.5 * vel;
    }
  } else {
    // charley (42 fermé, 46 ouvert) : bruit filtré passe-haut
    const open = pitch === 46;
    const len = Math.min(out.length - i0, Math.ceil((open ? 0.4 : 0.08) * sr));
    const rand = mulberry32(0x4a7 ^ pitch);
    let last = 0;
    for (let i = 0; i < len; i++) {
      const t = i / sr;
      const w = rand() * 2 - 1;
      const hp = w - last; // passe-haut 1er ordre
      last = w;
      out[i0 + i] += hp * Math.exp(-t * (open ? 10 : 45)) * vel * 0.5;
    }
  }
}

/** Rend la partition en PCM mono 16-bit-ready (Float32). */
export function renderScore(score: ScoreData, sampleRate = 44100): Float32Array {
  const beats = scoreDurationBeats(score);
  const seconds = beats * (60 / score.tempo) + 2.5;
  const out = new Float32Array(Math.ceil(seconds * sampleRate));
  const beatSec = 60 / score.tempo;
  for (const lane of score.lanes) {
    for (const n of lane.notes) {
      if (n.rest) continue;
      const start = n.s * beatSec;
      const dur = effectiveBeats(n) * beatSec;
      const vel = Math.max(0.05, Math.min(1.2, n.v * dynVelocity(n.dyn)));
      switch (lane.instrument) {
        case "piano":
          addPiano(out, sampleRate, start, dur, vel, midiToFreq(n.p));
          break;
        case "bass":
          addBass(out, sampleRate, start, dur, vel, midiToFreq(n.p));
          break;
        case "guitar_clean":
          addGuitar(out, sampleRate, start, dur, vel, midiToFreq(n.p), 1);
          break;
        case "guitar_drive":
          addGuitar(out, sampleRate, start, dur, vel, midiToFreq(n.p), 3);
          break;
        case "guitar_disto":
          addGuitar(out, sampleRate, start, dur, vel, midiToFreq(n.p), 8);
          break;
        case "drums":
          addDrum(out, sampleRate, start, n.p, vel);
          break;
      }
    }
  }
  // limite douce
  for (let i = 0; i < out.length; i++) out[i] = Math.tanh(out[i]);
  return out;
}
