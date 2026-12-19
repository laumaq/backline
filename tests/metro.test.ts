import { test } from "node:test";
import assert from "node:assert/strict";
import { beatIntervalMs, beatTimeMs, bpmFromTaps, isAccent } from "../src/lib/metro.ts";

test("beatIntervalMs : 120 BPM = 500 ms", () => {
  assert.equal(beatIntervalMs(120), 500);
  assert.ok(Math.abs(beatIntervalMs(90) - 666.6667) < 0.001);
});

test("beatTimeMs : temps n depuis le départ", () => {
  assert.equal(beatTimeMs(120, 0), 0);
  assert.equal(beatTimeMs(120, 4), 2000);
});

test("isAccent : premier temps de chaque mesure", () => {
  assert.equal(isAccent(0, 4), true);
  assert.equal(isAccent(1, 4), false);
  assert.equal(isAccent(4, 4), true);
  assert.equal(isAccent(3, 3), true);
});

test("bpmFromTaps : 4 taps à 500 ms -> 120 BPM", () => {
  assert.equal(bpmFromTaps([0, 500, 1000, 1500]), 120);
});

test("bpmFromTaps : taps désordonnés + intervalle aberrant ignoré", () => {
  assert.equal(bpmFromTaps([1500, 0, 500, 1000, 99999]), 120);
});

test("bpmFromTaps : < 2 taps -> null", () => {
  assert.equal(bpmFromTaps([123]), null);
  assert.equal(bpmFromTaps([]), null);
});
