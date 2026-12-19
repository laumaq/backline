import { test } from "node:test";
import assert from "node:assert/strict";
import { checkUpload, QUOTA_BYTES, MAX_FILE_BYTES } from "../src/lib/uploadPolicy.ts";

const base = {
  bucket: "tracks",
  fileName: "morceau.wav",
  contentType: "audio/wav",
  sizeBytes: 10 * 1024 * 1024,
  plan: "free",
  usedBytes: 0,
};

test("accepte un WAV audio dans tracks (free, sous quota)", () => {
  assert.deepEqual(checkUpload(base), { ok: true });
});

test("accepte les principaux formats audio", () => {
  for (const ext of ["mp3", "ogg", "flac", "m4a", "opus", "wav"]) {
    const r = checkUpload({ ...base, fileName: `x.${ext}`, contentType: "audio/mpeg" });
    assert.equal(r.ok, true, ext);
  }
});

test("refuse un .exe dans tracks (type non autorisé)", () => {
  const r = checkUpload({ ...base, fileName: "virus.exe", contentType: "application/x-msdownload" });
  assert.equal(r.ok, false);
  assert.equal((r as { status: number }).status, 415);
});

test("refuse un .zip dans partitions", () => {
  const r = checkUpload({
    ...base, bucket: "partitions", fileName: "pack.zip", contentType: "application/zip",
  });
  assert.equal(r.ok, false);
});

test("accepte PDF, images et GuitarPro dans partitions", () => {
  for (const [name, mime] of [
    ["tab.pdf", "application/pdf"],
    ["scan.png", "image/png"],
    ["riff.gp5", "application/octet-stream"],
    ["riff.gpx", "application/octet-stream"],
    ["riff.ptb", "application/octet-stream"],
  ] as const) {
    const r = checkUpload({ ...base, bucket: "partitions", fileName: name, contentType: mime });
    assert.equal(r.ok, true, name);
  }
});

test("refuse un fichier au-delà de la taille max", () => {
  const r = checkUpload({ ...base, sizeBytes: MAX_FILE_BYTES.tracks + 1 });
  assert.equal(r.ok, false);
  assert.equal((r as { status: number }).status, 413);
});

test("refuse quand le quota free est dépassé", () => {
  const r = checkUpload({ ...base, usedBytes: QUOTA_BYTES.free - 1, sizeBytes: 10 });
  assert.equal(r.ok, false);
  assert.match((r as { reason: string }).reason, /quota/);
});

test("accepte la même conso en pro (quota 20 Go)", () => {
  const r = checkUpload({
    ...base,
    plan: "pro",
    usedBytes: QUOTA_BYTES.free + 5 * 1024 ** 3,
    sizeBytes: 10 * 1024 * 1024,
  });
  assert.deepEqual(r, { ok: true });
});

test("bucket inconnu -> 400", () => {
  const r = checkUpload({ ...base, bucket: "documents" });
  assert.equal(r.ok, false);
  assert.equal((r as { status: number }).status, 400);
});
