import { test } from "node:test";
import assert from "node:assert/strict";
import { expandRecurrence, INDEFINITE_HORIZON } from "../src/lib/recurrence.ts";

const start = new Date(2026, 11, 15, 20, 0); // 15/12/2026 20:00

test("none -> une seule occurrence", () => {
  assert.deepEqual(expandRecurrence(start, "none"), [start]);
});

test("weekly x4", () => {
  const r = expandRecurrence(start, "weekly", null, 4);
  assert.equal(r.length, 4);
  assert.deepEqual(r[3], new Date(2027, 0, 5, 20, 0));
});

test("daily avec until inclus", () => {
  const r = expandRecurrence(start, "daily", new Date(2026, 11, 18));
  assert.equal(r.length, 4);
});

test("monthly : 31 janvier -> 28 février -> 31 mars", () => {
  const r = expandRecurrence(new Date(2026, 0, 31, 20), "monthly", null, 3);
  assert.deepEqual(r[1], new Date(2026, 1, 28, 20));
  assert.deepEqual(r[2], new Date(2026, 2, 31, 20));
});

test("indéfini = horizon 52", () => {
  assert.equal(expandRecurrence(start, "weekly").length, INDEFINITE_HORIZON);
});
