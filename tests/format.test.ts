import { test } from "node:test";
import assert from "node:assert/strict";
import {
  fmt,
  fmtDuration,
  tsToSec,
  secToTs,
  slugify,
  splitTimestamps,
  frDate,
} from "../src/lib/format.ts";

test("fmt formate en mm:ss avec padding", () => {
  assert.equal(fmt(0), "00:00");
  assert.equal(fmt(5), "00:05");
  assert.equal(fmt(65), "01:05");
  assert.equal(fmt(599), "09:59");
  assert.equal(fmt(3600), "60:00");
});

test("fmt borne les valeurs négatives à 0", () => {
  assert.equal(fmt(-12), "00:00");
});

test("fmt arrondit", () => {
  assert.equal(fmt(65.6), "01:06");
});

test("fmtDuration format court m:ss", () => {
  assert.equal(fmtDuration(0), "0:00");
  assert.equal(fmtDuration(65), "1:05");
  assert.equal(fmtDuration(599), "9:59");
});

test("fmtDuration format long h:mm:ss au-delà d'une heure", () => {
  assert.equal(fmtDuration(3600), "1:00:00");
  assert.equal(fmtDuration(3661), "1:01:01");
});

test("fmtDuration gère NaN/infini", () => {
  assert.equal(fmtDuration(NaN), "0:00");
  assert.equal(fmtDuration(Infinity), "0:00");
});

test("tsToSec convertit mm:ss", () => {
  assert.equal(tsToSec("00:00"), 0);
  assert.equal(tsToSec("01:05"), 65);
  assert.equal(tsToSec("12:34"), 754);
});

test("secToTs est l'inverse de tsToSec", () => {
  assert.equal(secToTs(754), "12:34");
  assert.equal(tsToSec(secToTs(754)), 754);
});

test("slugify supprime accents et espaces", () => {
  assert.equal(slugify("Corbo-rageux"), "corbo-rageux");
  assert.equal(slugify("L'été à la plage !"), "l-ete-a-la-plage");
  assert.equal(slugify("  Démo  #3  "), "demo-3");
});

test("slugify replie sur 'track' si vide", () => {
  assert.equal(slugify("!!!"), "track");
  assert.equal(slugify(""), "track");
});

test("splitTimestamps isole les #mm:ss", () => {
  const parts = splitTimestamps("cool à #01:23 et #00:05 fin");
  assert.deepEqual(parts, [
    { text: "cool à ", ts: null },
    { text: "#01:23", ts: "01:23" },
    { text: " et ", ts: null },
    { text: "#00:05", ts: "00:05" },
    { text: " fin", ts: null },
  ]);
});

test("splitTimestamps sans timestamp", () => {
  assert.deepEqual(splitTimestamps("rien ici"), [{ text: "rien ici", ts: null }]);
});

test("frDate formate en fr-BE", () => {
  const out = frDate("2026-03-15T10:00:00Z");
  assert.match(out, /15\/03\/2026|15-03-2026/);
});
