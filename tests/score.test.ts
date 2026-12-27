import test from "node:test";
import assert from "node:assert/strict";
import {
  emptyScore,
  renderScore,
  scoreDurationBeats,
  midiToFreq,
  type ScoreData,
} from "../src/lib/score.ts";

test("midiToFreq : la4 = 440 Hz, do4 = 261.63", () => {
  assert.equal(midiToFreq(69), 440);
  assert.ok(Math.abs(midiToFreq(60) - 261.6256) < 0.01);
});

test("durée = max(s+d) des notes, min 4 temps", () => {
  const s = emptyScore(120);
  assert.equal(scoreDurationBeats(s), 4);
  s.lanes.push({ instrument: "piano", notes: [{ p: 60, s: 8, d: 2, v: 1 }] });
  assert.equal(scoreDurationBeats(s), 10);
});

test("renderScore produit un PCM de la bonne longueur", () => {
  const s: ScoreData = {
    version: 1,
    tempo: 120,
    lanes: [{ instrument: "piano", notes: [{ p: 69, s: 0, d: 1, v: 1 }] }],
  };
  const out = renderScore(s, 8000);
  // 4 temps à 120 BPM = 2 s + 2.5 s de tail = 4.5 s
  assert.equal(out.length, Math.ceil(4.5 * 8000));
});

test("renderScore : déterministe et non silencieux pour chaque banque", () => {
  for (const instrument of [
    "piano",
    "guitar_clean",
    "guitar_drive",
    "guitar_disto",
    "bass",
    "drums",
  ] as const) {
    const s: ScoreData = {
      version: 1,
      tempo: 100,
      lanes: [
        {
          instrument,
          notes: [
            { p: instrument === "drums" ? 36 : 60, s: 0, d: 1, v: 0.9 },
            { p: instrument === "drums" ? 38 : 64, s: 1, d: 1, v: 0.9 },
            { p: instrument === "drums" ? 42 : 67, s: 2, d: 1, v: 0.9 },
          ],
        },
      ],
    };
    const a = renderScore(s, 8000);
    const b = renderScore(s, 8000);
    assert.deepEqual([...a.slice(0, 1000)], [...b.slice(0, 1000)], `${instrument} déterministe`);
    let energy = 0;
    for (let i = 0; i < a.length; i++) energy += a[i] * a[i];
    assert.ok(energy > 0.001, `${instrument} produit du son`);
  }
});

test("le tempo change la durée du rendu", () => {
  const mk = (tempo: number): ScoreData => ({
    version: 1,
    tempo,
    lanes: [{ instrument: "piano", notes: [{ p: 60, s: 0, d: 4, v: 1 }] }],
  });
  const slow = renderScore(mk(60), 8000);
  const fast = renderScore(mk(240), 8000);
  assert.ok(slow.length > fast.length);
});
