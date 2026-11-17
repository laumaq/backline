// ---------------------------------------------------------------------------
// Tempo & mesures
// ---------------------------------------------------------------------------

/**
 * Estime le tempo (BPM) d'un signal mono par autocorrélation de l'enveloppe
 * d'énergie (onset strength). Plage par défaut 60–200 BPM.
 * Retourne null si le signal est trop court ou (quasi) silencieux.
 */
export function estimateBpm(
  channel: Float32Array,
  sampleRate: number,
  minBpm = 60,
  maxBpm = 200
): number | null {
  const hop = Math.max(1, Math.round(sampleRate * 0.01)); // fenêtre glissante ~10 ms
  const n = Math.floor(channel.length / hop);
  if (n < 20) return null;

  // Enveloppe RMS
  const env = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    let s = 0;
    const start = i * hop;
    for (let j = 0; j < hop; j++) {
      const v = channel[start + j];
      s += v * v;
    }
    env[i] = Math.sqrt(s / hop);
  }
  let mean = 0;
  for (let i = 0; i < n; i++) mean += env[i];
  mean /= n;
  if (mean < 1e-4) return null; // silence

  // Onset strength = diff positif de l'enveloppe, lissé (~50 ms) pour être
  // robuste aux décalages d'une frame quand le tempo n'est pas rond.
  const raw = new Float64Array(n);
  for (let i = 1; i < n; i++) raw[i] = Math.max(0, env[i] - env[i - 1]);
  const smoothWin = 5;
  const onset = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    let s = 0;
    let c = 0;
    for (let j = Math.max(0, i - smoothWin); j <= Math.min(n - 1, i + smoothWin); j++) {
      s += raw[j];
      c++;
    }
    onset[i] = s / c;
  }

  const fps = sampleRate / hop; // ~100 images/s
  const lagMin = Math.max(1, Math.floor((fps * 60) / maxBpm));
  const lagMax = Math.min(n - 1, Math.ceil((fps * 60) / minBpm));

  // Autocorrélation normalisée
  const r: number[] = [];
  let maxR = 0;
  for (let lag = lagMin; lag <= lagMax; lag++) {
    let num = 0;
    let e1 = 0;
    let e2 = 0;
    for (let i = 0; i + lag < n; i++) {
      num += onset[i] * onset[i + lag];
      e1 += onset[i] * onset[i];
      e2 += onset[i + lag] * onset[i + lag];
    }
    const den = Math.sqrt(e1 * e2);
    const val = den > 0 ? num / den : 0;
    r[lag] = val;
    if (val > maxR) maxR = val;
  }
  if (maxR < 0.05) return null;

  // Parmi les lags proches du max, on prend le plus petit (tempo fondamental,
  // évite de détecter la moitié du vrai tempo)
  let bestLag = 0;
  for (let lag = lagMin; lag <= lagMax; lag++) {
    if (r[lag] >= maxR - 0.02) {
      bestLag = lag;
      break;
    }
  }
  const bpm = (fps * 60) / bestLag;
  return Math.round(bpm * 10) / 10;
}

/** Mesure/temps (1-based) à partir d'un temps en secondes. */
export function measureOf(
  sec: number,
  bpm: number,
  offsetSec = 0,
  beatsPerBar = 4
): { bar: number; beat: number; beatFloat: number } {
  const beatDur = 60 / bpm;
  const t = Math.max(0, sec - offsetSec);
  const beatIndex = t / beatDur; // 0-based, peut être flottant
  const bar = Math.floor(beatIndex / beatsPerBar) + 1;
  const beatFloat = (beatIndex % beatsPerBar) + 1;
  return { bar, beat: Math.floor(beatFloat), beatFloat };
}

export const fmtMeasure = (
  sec: number,
  bpm: number,
  offsetSec = 0,
  beatsPerBar = 4
): string => {
  const { bar, beat } = measureOf(sec, bpm, offsetSec, beatsPerBar);
  return `M${bar}.${beat}`;
};

export function measureRangeToSeconds(
  startBar: number,
  endBar: number,
  bpm: number,
  offsetSec = 0,
  beatsPerBar = 4
): { startSec: number; endSec: number } {
  const barDuration = (60 / bpm) * beatsPerBar;
  return {
    startSec: offsetSec + (startBar - 1) * barDuration,
    endSec: offsetSec + endBar * barDuration,
  };
}

/**
 * Détecte le tempo d'un fichier audio (navigateur uniquement) :
 * fetch + decodeAudioData + estimateBpm sur le canal 0.
 */
export async function detectTempo(url: string): Promise<number | null> {
  const res = await fetch(url);
  if (!res.ok) return null;
  const buf = await res.arrayBuffer();
  const Ctx =
    window.AudioContext ||
    (window as unknown as { webkitAudioContext?: typeof AudioContext })
      .webkitAudioContext;
  if (!Ctx) return null;
  const ctx = new Ctx();
  try {
    const audio = await ctx.decodeAudioData(buf);
    return estimateBpm(audio.getChannelData(0), audio.sampleRate);
  } finally {
    void ctx.close?.();
  }
}
