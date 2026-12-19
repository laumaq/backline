import { test } from "node:test";
import assert from "node:assert/strict";
import { rateLimit } from "../src/lib/ratelimit.ts";

test("rateLimit autorise jusqu'à max puis bloque", () => {
  const key = `test-${Math.random()}`;
  for (let i = 0; i < 3; i++) assert.equal(rateLimit(key, 3, 60_000), true);
  assert.equal(rateLimit(key, 3, 60_000), false);
  assert.equal(rateLimit(key, 3, 60_000), false);
});

test("rateLimit isole les clés", () => {
  const a = `a-${Math.random()}`;
  const b = `b-${Math.random()}`;
  rateLimit(a, 1, 60_000);
  assert.equal(rateLimit(a, 1, 60_000), false);
  assert.equal(rateLimit(b, 1, 60_000), true);
});
