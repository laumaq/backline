// Accordeur : fréquence -> note (A4 = 440 Hz) avec écart en cents, et détection
// de hauteur par autocorrélation (précision : interpolation parabolique).
// Logique pure, testée avec des sinus synthétisés.

export const NOTE_NAMES = [
  "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B",
] as const;

export type NoteInfo = {
  name: string; // ex. "A"
  octave: number; // ex. 4
  midi: number; // ex. 69
  cents: number; // écart par rapport à la note tempérée, -50..+50
  freq: number; // fréquence détectée
};

/** Fréquence de référence du La4. */
export const A4 = 440;

/** Convertit une fréquence en note + écart en cents (midi = 69 + 12*log2(f/440)). */
export const freqToNote = (freq: number): NoteInfo | null => {
  if (!Number.isFinite(freq) || freq <= 0) return null;
  const midiFloat = 69 + 12 * Math.log2(freq / A4);
  const midi = Math.round(midiFloat);
  const cents = Math.round((midiFloat - midi) * 100);
  const name = NOTE_NAMES[((midi % 12) + 12) % 12];
  const octave = Math.floor(midi / 12) - 1;
  return { name, octave, midi, cents, freq };
};

/**
 * Détection de hauteur par autocorrélation normalisée sur une fenêtre mono.
 * Cherche le lag entre minFreq et maxFreq (Hz) ; interpolation parabolique
 * sur le pic pour affiner. Retourne null si aucune corrélation suffisante.
 */
export const detectPitch = (
  samples: ArrayLike<number>,
  sampleRate: number,
  minFreq = 40,
  maxFreq = 1200
): number | null => {
  const n = samples.length;
  const minLag = Math.max(2, Math.floor(sampleRate / maxFreq));
  const maxLag = Math.min(n - 1, Math.ceil(sampleRate / minFreq));
  if (maxLag <= minLag) return null;

  // Normalisation (soustraction de la moyenne) pour robustesse au DC offset.
  let mean = 0;
  for (let i = 0; i < n; i++) mean += samples[i];
  mean /= n;

  const corrAt = (lag: number) => {
    let corr = 0, e0 = 0, e1 = 0;
    for (let i = 0; i + lag < n; i++) {
      corr += (samples[i] - mean) * (samples[i + lag] - mean);
      e0 += (samples[i] - mean) ** 2;
      e1 += (samples[i + lag] - mean) ** 2;
    }
    return e0 > 0 && e1 > 0 ? corr / Math.sqrt(e0 * e1) : 0;
  };
  // Passe 1 : corrélation max (les multiples de la période y figurent aussi).
  let bestCorr = 0;
  for (let lag = minLag; lag <= maxLag; lag++) {
    bestCorr = Math.max(bestCorr, corrAt(lag));
  }
  if (bestCorr < 0.3) return null; // pas de périodicité claire
  // Passe 2 : plus petit lag proche du max = période fondamentale.
  let bestLag = -1;
  for (let lag = minLag; lag <= maxLag; lag++) {
    if (corrAt(lag) >= bestCorr - 0.02) {
      bestLag = lag;
      break;
    }
  }
  if (bestLag < 0) return null;

  // Interpolation parabolique autour du pic pour sub-Lag de précision.
  let refined = bestLag;
  if (bestLag > minLag && bestLag < maxLag) {
    const y0 = corrAt(bestLag - 1), y1 = corrAt(bestLag), y2 = corrAt(bestLag + 1);
    const denom = y0 - 2 * y1 + y2;
    if (Math.abs(denom) > 1e-9) {
      refined = bestLag + 0.5 * (y0 - y2) / denom;
    }
  }
  return sampleRate / refined;
};
