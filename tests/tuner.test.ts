import { test } from "node:test";
import assert from "node:assert/strict";
import { detectPitch, freqToNote, A4 } from "../src/lib/tuner.ts";

const sine = (freq: number, sampleRate: number, seconds: number, amp = 0.8) => {
  const n = Math.floor(sampleRate * seconds);
  const out = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    out[i] = amp * Math.sin((2 * Math.PI * freq * i) / sampleRate);
  }
  return out;
};

test("freqToNote : La4 = A4, 0 cent", () => {
  const n = freqToNote(440)!;
  assert.equal(n.name, "A");
  assert.equal(n.octave, 4);
  assert.equal(n.midi, 69);
  assert.equal(n.cents, 0);
});

test("freqToNote : Do4 (261.63 Hz) et Mi4 (329.63)", () => {
  assert.equal(freqToNote(261.63)!.name, "C");
  assert.equal(freqToNote(261.63)!.octave, 4);
  assert.equal(freqToNote(329.63)!.name, "E");
  assert.equal(freqToNote(329.63)!.octave, 4);
});

test("freqToNote : 445 Hz = A4 + ~19 cents", () => {
  const n = freqToNote(445)!;
  assert.equal(n.name, "A");
  assert.ok(n.cents >= 18 && n.cents <= 20, `cents=${n.cents}`);
});

test("freqToNote : invalide -> null", () => {
  assert.equal(freqToNote(0), null);
  assert.equal(freqToNote(-10), null);
  assert.equal(freqToNote(NaN), null);
});

test("detectPitch : sinus 440 Hz -> ~440 Hz", () => {
  const sr = 44100;
  const f = detectPitch(sine(440, sr, 0.2), sr)!;
  assert.ok(Math.abs(f - 440) < 1, `f=${f}`);
});

test("detectPitch : corde grave Mi2 (82.41 Hz) guitare", () => {
  const sr = 44100;
  const f = detectPitch(sine(82.41, sr, 0.3), sr, 40, 1200)!;
  assert.ok(Math.abs(f - 82.41) < 0.5, `f=${f}`);
  const n = freqToNote(f)!;
  assert.equal(n.name, "E");
  assert.equal(n.octave, 2);
});

test("detectPitch : La3 (220 Hz) avec bruit -> ~220 Hz", () => {
  const sr = 22050;
  const s = sine(220, sr, 0.25);
  for (let i = 0; i < s.length; i++) s[i] += 0.05 * (Math.sin(i * 12.9898) * 43758.5453 % 1);
  const f = detectPitch(s, sr)!;
  assert.ok(Math.abs(f - 220) < 2, `f=${f}`);
});

test("detectPitch : silence -> null", () => {
  const sr = 44100;
  assert.equal(detectPitch(new Float64Array(2048), sr), null);
});

test("A4 = 440", () => assert.equal(A4, 440));
