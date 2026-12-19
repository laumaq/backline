// Métronome : intervalles de temps purs (BPM -> ms), accents, tap tempo.
// Logique pure, testée.

/** Durée d'un temps en ms. */
export const beatIntervalMs = (bpm: number): number => 60000 / bpm;

/** Instant du n-ième temps (0-based) depuis le départ, en ms. */
export const beatTimeMs = (bpm: number, beatIndex: number): number =>
  beatIndex * beatIntervalMs(bpm);

/** Le premier temps de chaque mesure est accentué. */
export const isAccent = (beatIndex: number, beatsPerBar: number): boolean =>
  beatsPerBar > 0 && beatIndex % beatsPerBar === 0;

/**
 * BPM depuis des taps (timestamps ms) : moyenne des intervalles.
 * Retourne null si moins de 2 taps ou intervalle aberrant.
 */
export const bpmFromTaps = (tapsMs: number[]): number | null => {
  if (tapsMs.length < 2) return null;
  const sorted = [...tapsMs].sort((a, b) => a - b);
  const intervals = sorted.slice(1).map((t, i) => t - sorted[i]);
  const valid = intervals.filter((d) => d >= 200 && d <= 3000); // 20..300 BPM
  if (valid.length === 0) return null;
  const mean = valid.reduce((a, b) => a + b, 0) / valid.length;
  return Math.round(60000 / mean);
};
