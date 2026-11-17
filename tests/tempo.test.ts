import { test } from "node:test";
import assert from "node:assert/strict";
import {
  estimateBpm,
  fmtMeasure,
  measureOf,
  measureRangeToSeconds,
} from "../src/lib/tempo.ts";
import { fmtCs } from "../src/lib/format.ts";

// Génère une piste de "clics" à un tempo donné (burst de bruit décroissant)
function clickTrack(bpm: number, seconds = 8, sampleRate = 8000): Float32Array {
  const n = Math.floor(seconds * sampleRate);
  const out = new Float32Array(n);
  const interval = (60 / bpm) * sampleRate;
  for (let start = 0; start < n; start += interval) {
    const s0 = Math.floor(start); // index entier requis pour un TypedArray
    const len = Math.min(Math.floor(sampleRate * 0.05), n - s0);
    for (let i = 0; i < len; i++) {
      out[s0 + i] += (Math.random() * 2 - 1) * Math.exp(-i / (sampleRate * 0.01));
    }
  }
  return out;
}

test("estimateBpm détecte ~120 BPM", () => {
  const bpm = estimateBpm(clickTrack(120), 8000);
  assert.ok(bpm !== null);
  assert.ok(Math.abs(bpm! - 120) <= 2, `attendu ~120, obtenu ${bpm}`);
});

test("estimateBpm détecte ~90 BPM", () => {
  const bpm = estimateBpm(clickTrack(90), 8000);
  assert.ok(bpm !== null);
  assert.ok(Math.abs(bpm! - 90) <= 2, `attendu ~90, obtenu ${bpm}`);
});

test("estimateBpm retourne null sur du silence", () => {
  assert.equal(estimateBpm(new Float32Array(8000 * 4), 8000), null);
});

test("estimateBpm retourne null sur un signal trop court", () => {
  assert.equal(estimateBpm(new Float32Array(100), 8000), null);
});

test("measureOf : début = M1.1", () => {
  assert.deepEqual(measureOf(0, 120, 0, 4), { bar: 1, beat: 1, beatFloat: 1 });
});

test("measureOf à 120 BPM : 1 temps = 0.5 s, 4 temps = 1 mesure", () => {
  // t = 2.0 s → 4 temps → mesure 2, temps 1
  const m = measureOf(2.0, 120, 0, 4);
  assert.equal(m.bar, 2);
  assert.equal(m.beat, 1);
  // t = 0.5 s → temps 2 de la mesure 1
  const m2 = measureOf(0.5, 120, 0, 4);
  assert.equal(m2.bar, 1);
  assert.equal(m2.beat, 2);
});

test("measureOf respecte l'offset de départ", () => {
  const m = measureOf(1.0, 120, 1.0, 4);
  assert.equal(m.bar, 1);
  assert.equal(m.beat, 1);
});

test("measureOf en 3/4", () => {
  // 120 BPM, 3 temps/mesure : 1 mesure = 1.5 s ; t=1.5 → M2.1
  const m = measureOf(1.5, 120, 0, 3);
  assert.equal(m.bar, 2);
  assert.equal(m.beat, 1);
});

test("fmtMeasure formate M{mesure}.{temps}", () => {
  assert.equal(fmtMeasure(2.0, 120, 0, 4), "M2.1");
  assert.equal(fmtMeasure(0.75, 120, 0, 4), "M1.2");
});

test("measureRangeToSeconds convertit les bornes inclusives d'une structure", () => {
  assert.deepEqual(measureRangeToSeconds(3, 4, 120, 1, 4), {
    startSec: 5,
    endSec: 9,
  });
});

test("fmtCs formate mm:ss.cc", () => {
  assert.equal(fmtCs(0), "00:00.00");
  assert.equal(fmtCs(65.37), "01:05.37");
  assert.equal(fmtCs(-3), "00:00.00");
});
