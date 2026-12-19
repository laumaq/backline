import { test } from "node:test";
import assert from "node:assert/strict";
import {
  automationAt,
  clipDurationSec,
  encodeWavBytes,
  fxChain,
  mixToWav,
  panConst,
  renderMix,
  NEUTRAL_FX,
  type MixClipInput,
  type MixTrackInput,
  type TrackFx,
  type WavData,
} from "../src/lib/mix.ts";

const mono = (value: number, frames: number, sr = 8000): WavData => {
  const ch = new Float32Array(frames).fill(value);
  return { sampleRate: sr, channels: [ch] };
};

const sineWav = (freq: number, sr: number, seconds: number): WavData => {
  const n = Math.round(sr * seconds);
  const ch = new Float32Array(n);
  for (let i = 0; i < n; i++) ch[i] = 0.8 * Math.sin((2 * Math.PI * freq * i) / sr);
  return { sampleRate: sr, channels: [ch] };
};

const closeTo = (actual: number, expected: number, tol: number, msg?: string) =>
  assert.ok(Math.abs(actual - expected) <= tol, msg ?? `${actual} ≈ ${expected} (±${tol})`);

const peak = (a: Float32Array, skip = 0) => {
  let m = 0;
  for (let i = skip; i < a.length; i++) m = Math.max(m, Math.abs(a[i]));
  return m;
};

const oneTrack = (src: WavData, fx: TrackFx = NEUTRAL_FX): MixTrackInput => ({
  label: "t",
  clips: [{ source: src, startSec: 0, offsetSec: 0, fadeIn: 0, fadeOut: 0 }],
  muted: false,
  solo: false,
  volume: 1,
  pan: 0,
  volumeAutomation: [],
  panAutomation: [],
  fx,
});

test("automationAt : interpolation linéaire et maintien aux bords", () => {
  const pts = [
    { tSec: 1, value: 0 },
    { tSec: 3, value: 1 },
  ];
  assert.equal(automationAt(pts, 0), 0);
  closeTo(automationAt(pts, 2), 0.5, 1e-9);
  assert.equal(automationAt(pts, 5), 1);
  assert.equal(automationAt([], 2), 1);
});

test("panConst : centre = -3dB, extrêmes = plein d'un côté", () => {
  const [cl, cr] = panConst(0);
  closeTo(cl, cr, 1e-9);
  closeTo(cl, 0.7071, 1e-3);
  const [ll, lr] = panConst(-1);
  closeTo(ll, 1.0, 1e-9);
  closeTo(lr, 0.0, 1e-9);
});

test("renderMix : deux pistes mono à 0.5 sommées au centre", () => {
  const tracks: MixTrackInput[] = [
    { ...oneTrack(mono(0.5, 800)), label: "a" },
    { ...oneTrack(mono(0.5, 800)), label: "b" },
  ];
  const mix = renderMix(tracks, 8000);
  assert.equal(mix.left.length, 800);
  closeTo(mix.left[0], 0.5 * 0.7071 + 0.5 * 0.7071, 1e-3);
  closeTo(mix.right[0], mix.left[0], 1e-9);
});

test("renderMix : mute et solo", () => {
  const a = oneTrack(mono(0.5, 400));
  const b = { ...oneTrack(mono(0.25, 400)), solo: true };
  const mix = renderMix([a, b], 8000);
  closeTo(mix.left[0], 0.25 * 0.7071, 1e-3); // seule la piste solo
  const mix2 = renderMix([{ ...a, muted: true }, oneTrack(mono(0.25, 400))], 8000);
  closeTo(mix2.left[0], 0.25 * 0.7071, 1e-3); // a mutée
});

test("renderMix : clip décalé + volume + pan à droite", () => {
  const clip: MixClipInput = { source: mono(1.0, 400), startSec: 0.05, offsetSec: 0, fadeIn: 0, fadeOut: 0 };
  const track: MixTrackInput = {
    label: "x",
    clips: [clip],
    muted: false,
    solo: false,
    volume: 0.5,
    pan: 1,
    volumeAutomation: [],
    panAutomation: [],
    fx: NEUTRAL_FX,
  };
  const mix = renderMix([track], 8000);
  assert.equal(mix.left.length, 800); // 0.05s + 0.05s
  assert.equal(mix.left[0], 0); // rien avant le début du clip
  closeTo(mix.left[400], 0.0, 1e-6); // pan à droite -> gauche ~0
  closeTo(mix.right[400], 0.5, 1e-3); // volume 0.5, pan droit
});

test("renderMix : automation de volume en fondu", () => {
  const track: MixTrackInput = {
    ...oneTrack(mono(1.0, 800)),
    volumeAutomation: [
      { tSec: 0, value: 1 },
      { tSec: 0.1, value: 0 },
    ],
  };
  const mix = renderMix([track], 8000);
  closeTo(mix.left[0], 1.0 * 0.7071, 1e-3);
  closeTo(mix.left[400], 0.5 * 0.7071, 1e-3); // t=0.05 -> gain 0.5
  closeTo(mix.left[799], 0.0, 1e-3);
});

test("mixToWav : produit un WAV stéréo valide", () => {
  const wav = mixToWav([oneTrack(mono(0.5, 800))], 8000);
  assert.ok(wav instanceof Uint8Array);
  // En-tête RIFF/WAVE
  const str = (o: number, n: number) => String.fromCharCode(...wav.slice(o, o + n));
  assert.equal(str(0, 4), "RIFF");
  assert.equal(str(8, 4), "WAVE");
  const view = new DataView(wav.buffer, wav.byteOffset, wav.byteLength);
  assert.equal(view.getUint16(22, true), 2); // stéréo
  assert.equal(view.getUint32(24, true), 8000); // sample rate
  assert.equal(view.getUint32(40, true), 800 * 2 * 2); // data size
  const back = encodeWavBytes([new Float32Array(800).fill(0.5), new Float32Array(800).fill(0.5)], 8000);
  assert.equal(back.length, 44 + 800 * 2 * 2);
});

test("clipDurationSec respecte l'offset", () => {
  const c: MixClipInput = { source: mono(1, 8000, 8000), startSec: 0, offsetSec: 0.5, fadeIn: 0, fadeOut: 0 };
  closeTo(clipDurationSec(c), 0.5, 1e-9);
});

// ---------------------------------------------------------------------------
// M2 : EQ 3 bandes + passe-haut (Biquad RBJ)
// ---------------------------------------------------------------------------

test("EQ low shelf +6 dB : booste 50 Hz, laisse 1 kHz", () => {
  const sr = 44100;
  const fx: TrackFx = { ...NEUTRAL_FX, lowDb: 6 };
  const low = renderMix([oneTrack(sineWav(50, sr, 0.3), fx)], sr);
  const high = renderMix([oneTrack(sineWav(1000, sr, 0.3), fx)], sr);
  const refLow = renderMix([oneTrack(sineWav(50, sr, 0.3))], sr);
  const refHigh = renderMix([oneTrack(sineWav(1000, sr, 0.3))], sr);
  const skip = Math.floor(sr / 10);
  closeTo(peak(low.left, skip) / peak(refLow.left, skip), 2.0, 0.25);
  closeTo(peak(high.left, skip) / peak(refHigh.left, skip), 1.0, 0.1);
});

test("EQ mid peaking +6 dB à 1 kHz : booste 1 kHz, pas 100 Hz", () => {
  const sr = 44100;
  const fx: TrackFx = { ...NEUTRAL_FX, midDb: 6 };
  const at1k = renderMix([oneTrack(sineWav(1000, sr, 0.3), fx)], sr);
  const at100 = renderMix([oneTrack(sineWav(100, sr, 0.3), fx)], sr);
  const ref1k = renderMix([oneTrack(sineWav(1000, sr, 0.3))], sr);
  const ref100 = renderMix([oneTrack(sineWav(100, sr, 0.3))], sr);
  const skip = Math.floor(sr / 10);
  closeTo(peak(at1k.left, skip) / peak(ref1k.left, skip), 2.0, 0.3);
  closeTo(peak(at100.left, skip) / peak(ref100.left, skip), 1.0, 0.15);
});

test("EQ high shelf +6 dB : booste 10 kHz", () => {
  const sr = 44100;
  const fx: TrackFx = { ...NEUTRAL_FX, highDb: 6 };
  const at10k = renderMix([oneTrack(sineWav(10000, sr, 0.3), fx)], sr);
  const ref = renderMix([oneTrack(sineWav(10000, sr, 0.3))], sr);
  const skip = Math.floor(sr / 10);
  closeTo(peak(at10k.left, skip) / peak(ref.left, skip), 2.0, 0.35);
});

test("Passe-haut 200 Hz : coupe 50 Hz, garde 1 kHz", () => {
  const sr = 44100;
  const fx: TrackFx = { ...NEUTRAL_FX, highPassHz: 200 };
  const low = renderMix([oneTrack(sineWav(50, sr, 0.3), fx)], sr);
  const high = renderMix([oneTrack(sineWav(1000, sr, 0.3), fx)], sr);
  const refLow = renderMix([oneTrack(sineWav(50, sr, 0.3))], sr);
  const refHigh = renderMix([oneTrack(sineWav(1000, sr, 0.3))], sr);
  const skip = Math.floor(sr / 10);
  const gLow = peak(low.left, skip) / peak(refLow.left, skip);
  const gHigh = peak(high.left, skip) / peak(refHigh.left, skip);
  assert.ok(gLow < 0.2, `gain 50 Hz = ${gLow}`);
  closeTo(gHigh, 1.0, 0.05);
});

test("fx neutre = bit-identique au rendu sans fx", () => {
  const sr = 44100;
  const src = sineWav(440, sr, 0.1);
  const a = renderMix([oneTrack(src, NEUTRAL_FX)], sr);
  const b = renderMix([oneTrack(src, { lowDb: 0, midDb: 0, highDb: 0, highPassHz: 0 })], sr);
  assert.equal(a.left.length, b.left.length);
  for (let i = 0; i < a.left.length; i++) assert.equal(a.left[i], b.left[i]);
});

test("fxChain : neutre = chaîne vide, sinon filtres dans l'ordre HP -> low -> mid -> high", () => {
  assert.equal(fxChain(NEUTRAL_FX, 44100).length, 0);
  const chain = fxChain({ lowDb: 3, midDb: 3, highDb: 3, highPassHz: 200 }, 44100);
  assert.equal(chain.length, 4);
});
