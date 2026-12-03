// ---------------------------------------------------------------------------
// Édition audio côté client : remplacement d'une section d'un morceau par un
// extrait d'un autre enregistrement, avec raccord doux (crossfade) optionnel
// et égalisation automatique des niveaux (RMS). Fonctions pures, testables
// hors navigateur.
// ---------------------------------------------------------------------------

export type SpliceOptions = {
  /** Début de la zone remplacée dans la base (secondes). */
  startSec: number;
  /** Fin de la zone remplacée dans la base (secondes). */
  endSec: number;
  /** Début de l'extrait dans la source (secondes). */
  srcStartSec: number;
  /** Fin de l'extrait dans la source (secondes). */
  srcEndSec: number;
  /** Durée du crossfade à chaque jonction (0 = coupe sèche). */
  fadeSec?: number;
  /** Gain appliqué à l'extrait (1 = aucun). */
  gain?: number;
};

export type SplicePlan = {
  s0: number;
  s1: number;
  a0: number;
  a1: number;
  insertLen: number;
  outLen: number;
  fStart: number;
  fEnd: number;
};

const clamp = (v: number, min: number, max: number) =>
  Math.min(Math.max(v, min), max);

/**
 * Résout et borne les plages d'échantillons du splice.
 * Les durées négatives ou inversées lèvent une erreur.
 */
export function resolveSplice(
  baseLen: number,
  srcLen: number,
  sampleRate: number,
  opts: SpliceOptions
): SplicePlan {
  const s0 = clamp(Math.round(opts.startSec * sampleRate), 0, baseLen);
  const s1 = clamp(Math.round(opts.endSec * sampleRate), 0, baseLen);
  const a0 = clamp(Math.round(opts.srcStartSec * sampleRate), 0, srcLen);
  const a1 = clamp(Math.round(opts.srcEndSec * sampleRate), 0, srcLen);
  if (s1 <= s0) throw new Error("La zone à remplacer est vide.");
  if (a1 <= a0) throw new Error("L'extrait source est vide.");

  const insertLen = a1 - a0;
  const outLen = s0 + insertLen + (baseLen - s1);

  const f = Math.max(0, Math.round((opts.fadeSec ?? 0) * sampleRate));
  const fStart = Math.min(f, Math.floor(insertLen / 2), s0);
  const fEnd = Math.min(f, insertLen - fStart, baseLen - s1);

  return { s0, s1, a0, a1, insertLen, outLen, fStart, fEnd };
}

/** RMS d'une plage d'échantillons. */
export function rmsOf(
  channel: Float32Array,
  startSample = 0,
  endSample = channel.length
): number {
  const from = clamp(startSample, 0, channel.length);
  const to = clamp(endSample, from, channel.length);
  let sum = 0;
  for (let i = from; i < to; i++) sum += channel[i] * channel[i];
  return Math.sqrt(sum / Math.max(1, to - from));
}

/** Pic d'amplitude d'une plage d'échantillons. */
export function peakOf(
  channel: Float32Array,
  startSample = 0,
  endSample = channel.length
): number {
  const from = clamp(startSample, 0, channel.length);
  const to = clamp(endSample, from, channel.length);
  let peak = 0;
  for (let i = from; i < to; i++) {
    const a = Math.abs(channel[i]);
    if (a > peak) peak = a;
  }
  return peak;
}

/**
 * Gain à appliquer à l'extrait pour égaliser son niveau RMS avec la zone
 * remplacée de la base. Le gain est borné pour ne pas saturer (pic * gain
 * <= 0.99) ni amplifier démesurément un extrait quasi silencieux.
 */
export function levelMatchGain(
  insertSeg: Float32Array,
  targetRms: number,
  maxGain = 10
): number {
  const insertRms = rmsOf(insertSeg);
  if (insertRms < 1e-6 || targetRms < 1e-6) return 1;
  let gain = targetRms / insertRms;
  gain = Math.min(gain, maxGain);
  const peak = peakOf(insertSeg);
  if (peak > 0 && peak * gain > 0.99) gain = 0.99 / peak;
  return gain;
}

/**
 * Remplace la zone [startSec, endSec) de `base` par l'extrait
 * [srcStartSec, srcEndSec) de `insert`, avec crossfade linéaire aux jonctions
 * et gain sur l'extrait. Retourne un nouveau Float32Array.
 */
export function spliceChannel(
  base: Float32Array,
  insert: Float32Array,
  sampleRate: number,
  opts: SpliceOptions
): Float32Array<ArrayBuffer> {
  const plan = resolveSplice(base.length, insert.length, sampleRate, opts);
  const { s0, s1, a0, insertLen, outLen, fStart, fEnd } = plan;
  const gain = opts.gain ?? 1;

  const out = new Float32Array(outLen);
  out.set(base.subarray(0, s0));

  const seg = insert.subarray(a0, a0 + insertLen);

  for (let i = 0; i < fStart; i++) {
    const w = (i + 1) / (fStart + 1);
    out[s0 - fStart + i] = base[s0 - fStart + i] * (1 - w) + seg[i] * gain * w;
  }
  for (let k = fStart; k < insertLen - fEnd; k++) {
    out[s0 + k] = seg[k] * gain;
  }
  for (let j = 0; j < fEnd; j++) {
    const w = (j + 1) / (fEnd + 1);
    out[s0 + insertLen - fEnd + j] =
      seg[insertLen - fEnd + j] * gain * (1 - w) + base[s1 + j] * w;
  }

  out.set(base.subarray(s1), s0 + insertLen);
  return out;
}

/** Encode des canaux en WAV 16 bits PCM (Blob). */
export function encodeWav(channels: Float32Array[], sampleRate: number): Blob {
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
  view.setUint16(20, 1, true); // PCM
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
      const s = clamp(channels[c][i], -1, 1);
      view.setInt16(offset, s < 0 ? s * 0x8000 : s * 0x7fff, true);
      offset += 2;
    }
  }
  return new Blob([buffer], { type: "audio/wav" });
}

/** Convertit un AudioBuffer (navigateur) en Blob WAV. */
export function audioBufferToWavBlob(buffer: AudioBuffer): Blob {
  const channels: Float32Array[] = [];
  for (let c = 0; c < buffer.numberOfChannels; c++) {
    channels.push(buffer.getChannelData(c));
  }
  return encodeWav(channels, buffer.sampleRate);
}
