// ---------------------------------------------------------------------------
// Mix multipiste — moteur de rendu pur TS (testé, miroir de mobile/lib/core/
// mix.dart). Une piste = plusieurs clips placés sur la timeline ; par piste :
// volume, pan (loi de puissance constante), mute/solo, automation volume/pan,
// EQ 3 bandes + passe-haut (Biquad RBJ).
// ---------------------------------------------------------------------------

export type AutomationPoint = { tSec: number; value: number };

/** Source audio décodée : canaux normalisés [-1, 1]. */
export type WavData = {
  sampleRate: number;
  channels: Float32Array[];
};

export type MixClipInput = {
  source: WavData;
  startSec: number; // position sur la timeline du projet
  offsetSec: number; // point de départ dans le fichier source
  fadeIn: number;
  fadeOut: number;
};

export const clipDurationSec = (c: MixClipInput): number => {
  const frames = c.source.channels[0].length - Math.round(c.offsetSec * c.source.sampleRate);
  return frames < 0 ? 0 : frames / c.source.sampleRate;
};

// ---------------------------------------------------------------------------
// Biquad (RBJ audio EQ cookbook) : EQ 3 bandes + passe-haut, par piste.
// ---------------------------------------------------------------------------

export class Biquad {
  readonly b0: number;
  readonly b1: number;
  readonly b2: number;
  readonly a1: number;
  readonly a2: number;
  constructor(b0: number, b1: number, b2: number, a1: number, a2: number) {
    this.b0 = b0;
    this.b1 = b1;
    this.b2 = b2;
    this.a1 = a1;
    this.a2 = a2;
  }

  /** Forme directe II transposée ; s = état [x1, x2] mutable. */
  process(x: number, s: number[]): number {
    const y = this.b0 * x + s[0];
    s[0] = this.b1 * x - this.a1 * y + s[1];
    s[1] = this.b2 * x - this.a2 * y;
    return y;
  }

  static lowShelf(freq: number, gainDb: number, sr: number): Biquad {
    return Biquad._shelf(freq, gainDb, sr, true);
  }
  static highShelf(freq: number, gainDb: number, sr: number): Biquad {
    return Biquad._shelf(freq, gainDb, sr, false);
  }

  /** Peaking RBJ cookbook. */
  static peaking(freq: number, gainDb: number, q: number, sr: number): Biquad {
    const w0 = (2 * Math.PI * freq) / sr;
    const alpha = Math.sin(w0) / (2 * q);
    const a = Math.pow(10, gainDb / 40);
    const a0 = 1 + alpha / a;
    return new Biquad(
      (1 + alpha * a) / a0,
      (-2 * Math.cos(w0)) / a0,
      (1 - alpha * a) / a0,
      (-2 * Math.cos(w0)) / a0,
      (1 - alpha / a) / a0
    );
  }

  /** Shelf RBJ cookbook (Q = 1/√2). low=true -> low shelf, sinon high shelf. */
  private static _shelf(freq: number, gainDb: number, sr: number, low: boolean): Biquad {
    const w0 = (2 * Math.PI * freq) / sr;
    const cosW0 = Math.cos(w0);
    const a = Math.pow(10, gainDb / 40);
    const alpha = Math.sin(w0) / (2 * 0.7071);
    const twoSqrtAAlpha = 2 * Math.sqrt(a) * alpha;
    const a0 = low
      ? a + 1 + (a - 1) * cosW0 + twoSqrtAAlpha
      : a + 1 - (a - 1) * cosW0 + twoSqrtAAlpha;
    const b0 = low
      ? (a * (a + 1 - (a - 1) * cosW0 + twoSqrtAAlpha)) / a0
      : (a * (a + 1 + (a - 1) * cosW0 + twoSqrtAAlpha)) / a0;
    const b1 = low
      ? (2 * a * (a - 1 - (a + 1) * cosW0)) / a0
      : (-2 * a * (a - 1 + (a + 1) * cosW0)) / a0;
    const b2 = low
      ? (a * (a + 1 - (a - 1) * cosW0 - twoSqrtAAlpha)) / a0
      : (a * (a + 1 + (a - 1) * cosW0 - twoSqrtAAlpha)) / a0;
    const a1 = low
      ? (-2 * (a - 1 + (a + 1) * cosW0)) / a0
      : (2 * (a - 1 - (a + 1) * cosW0)) / a0;
    const a2 = low
      ? (a + 1 + (a - 1) * cosW0 - twoSqrtAAlpha) / a0
      : (a + 1 - (a - 1) * cosW0 - twoSqrtAAlpha) / a0;
    return new Biquad(b0, b1, b2, a1, a2);
  }

  /** Passe-haut Butterworth 2e ordre (Q = 1/√2). */
  static highPass(freq: number, sr: number, q = 0.7071): Biquad {
    const w0 = (2 * Math.PI * freq) / sr;
    const alpha = Math.sin(w0) / (2 * q);
    const a0 = 1 + alpha;
    return new Biquad(
      (1 + Math.cos(w0)) / 2 / a0,
      -(1 + Math.cos(w0)) / a0,
      (1 + Math.cos(w0)) / 2 / a0,
      (-2 * Math.cos(w0)) / a0,
      (1 - alpha) / a0
    );
  }
}

/** EQ 3 bandes + passe-haut appliqués à une piste (gains en dB, 0 = neutre). */
export type TrackFx = {
  lowDb: number; // low shelf 100 Hz
  midDb: number; // peaking 1 kHz, Q 1
  highDb: number; // high shelf 8 kHz
  highPassHz: number; // 0 = désactivé
};

export const NEUTRAL_FX: TrackFx = { lowDb: 0, midDb: 0, highDb: 0, highPassHz: 0 };

export const fxIsNeutral = (fx: TrackFx): boolean =>
  fx.lowDb === 0 && fx.midDb === 0 && fx.highDb === 0 && fx.highPassHz === 0;

/** Chaîne de filtres pour cette piste (dans l'ordre d'application). */
export const fxChain = (fx: TrackFx, sampleRate: number): Biquad[] => [
  ...(fx.highPassHz > 0 ? [Biquad.highPass(fx.highPassHz, sampleRate)] : []),
  ...(fx.lowDb !== 0 ? [Biquad.lowShelf(100, fx.lowDb, sampleRate)] : []),
  ...(fx.midDb !== 0 ? [Biquad.peaking(1000, fx.midDb, 1, sampleRate)] : []),
  ...(fx.highDb !== 0 ? [Biquad.highShelf(8000, fx.highDb, sampleRate)] : []),
];

export type MixTrackInput = {
  label: string;
  clips: MixClipInput[];
  muted: boolean;
  solo: boolean;
  volume: number; // 0..1 (fader)
  pan: number; // -1..1
  volumeAutomation: AutomationPoint[];
  panAutomation: AutomationPoint[];
  fx: TrackFx;
};

/** Interpolation linéaire d'une automation (valeur maintenue aux extrémités). */
export function automationAt(points: AutomationPoint[], t: number): number {
  if (points.length === 0) return 1.0;
  const sorted = [...points].sort((a, b) => a.tSec - b.tSec);
  if (t <= sorted[0].tSec) return sorted[0].value;
  if (t >= sorted[sorted.length - 1].tSec) return sorted[sorted.length - 1].value;
  for (let i = 0; i < sorted.length - 1; i++) {
    const a = sorted[i];
    const b = sorted[i + 1];
    if (t >= a.tSec && t <= b.tSec) {
      const f = (t - a.tSec) / (b.tSec - a.tSec);
      return a.value + (b.value - a.value) * f;
    }
  }
  return sorted[sorted.length - 1].value;
}

/** Pan stéréo à puissance constante : pan -1..1 -> [l, r]. */
export function panConst(pan: number): [number, number] {
  const p = Math.min(1, Math.max(-1, pan));
  const angle = ((p + 1) * Math.PI) / 4;
  return [Math.cos(angle), Math.sin(angle)];
}

export type StereoBuffer = { left: Float32Array; right: Float32Array };

/** Rend le mix : sommation stéréo 32 bits flottant de toutes les pistes. */
export function renderMix(tracks: MixTrackInput[], sampleRate: number): StereoBuffer {
  const anySolo = tracks.some((t) => t.solo);
  let totalFrames = 0;
  for (const t of tracks) {
    if (t.muted || (anySolo && !t.solo)) continue;
    for (const c of t.clips) {
      const end = Math.ceil((c.startSec + clipDurationSec(c)) * sampleRate);
      if (end > totalFrames) totalFrames = end;
    }
  }
  const left = new Float32Array(totalFrames);
  const right = new Float32Array(totalFrames);

  for (const t of tracks) {
    if (t.muted || (anySolo && !t.solo)) continue;
    const chain = fxChain(t.fx, sampleRate);
    const fxState = chain.map(() => [0, 0]);
    for (const clip of t.clips) {
      const src = clip.source;
      const srcOffset = Math.round(clip.offsetSec * src.sampleRate);
      const srcFrames = src.channels[0].length - srcOffset;
      if (srcFrames <= 0) continue;
      const startFrame = Math.round(clip.startSec * sampleRate);
      const fadeInFrames = Math.round(clip.fadeIn * sampleRate);
      const fadeOutFrames = Math.round(clip.fadeOut * sampleRate);

      for (let i = 0; i < srcFrames; i++) {
        const outFrame = startFrame + i;
        if (outFrame >= totalFrames) break;
        const tSec = outFrame / sampleRate;
        const vol = t.volume * automationAt(t.volumeAutomation, tSec);
        const pan = t.panAutomation.length === 0 ? t.pan : automationAt(t.panAutomation, tSec);
        const [pl, pr] = panConst(pan);
        let g = vol;
        if (fadeInFrames > 0 && i < fadeInFrames) {
          g *= (i + 1) / (fadeInFrames + 1);
        }
        if (fadeOutFrames > 0 && i >= srcFrames - fadeOutFrames) {
          g *= (srcFrames - i) / (fadeOutFrames + 1);
        }
        let mono =
          src.channels.length === 1
            ? src.channels[0][srcOffset + i]
            : (src.channels[0][srcOffset + i] + src.channels[1][srcOffset + i]) / 2;
        for (let f = 0; f < chain.length; f++) {
          mono = chain[f].process(mono, fxState[f]);
        }
        left[outFrame] += mono * g * pl;
        right[outFrame] += mono * g * pr;
      }
    }
  }
  return { left, right };
}

/** Encode WAV 16 bits stéréo (octets) — version pure de encodeWav (Blob). */
export function mixToWav(tracks: MixTrackInput[], sampleRate: number): Uint8Array {
  const mix = renderMix(tracks, sampleRate);
  return encodeWavBytes([mix.left, mix.right], sampleRate);
}

export function encodeWavBytes(channels: Float32Array[], sampleRate: number): Uint8Array {
  const numChannels = channels.length;
  const numFrames = channels[0]?.length ?? 0;
  const dataSize = numFrames * numChannels * 2;
  const buffer = new ArrayBuffer(44 + dataSize);
  const view = new DataView(buffer);
  const writeStr = (offset: number, s: string) => {
    for (let i = 0; i < s.length; i++) view.setUint8(offset + i, s.charCodeAt(i));
  };
  writeStr(0, "RIFF");
  view.setUint32(4, 36 + dataSize, true);
  writeStr(8, "WAVE");
  writeStr(12, "fmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, numChannels, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * numChannels * 2, true);
  view.setUint16(32, numChannels * 2, true);
  view.setUint16(34, 16, true);
  writeStr(36, "data");
  view.setUint32(40, dataSize, true);
  let offset = 44;
  for (let i = 0; i < numFrames; i++) {
    for (let c = 0; c < numChannels; c++) {
      const s = Math.min(1, Math.max(-1, channels[c][i]));
      view.setInt16(offset, s < 0 ? s * 0x8000 : s * 0x7fff, true);
      offset += 2;
    }
  }
  return new Uint8Array(buffer);
}
