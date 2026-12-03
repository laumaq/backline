import { test } from "node:test";
import assert from "node:assert/strict";
import {
  encodeWav,
  levelMatchGain,
  peakOf,
  resolveSplice,
  rmsOf,
  spliceChannel,
} from "../src/lib/audioEdit.ts";

const SR = 1000; // 1 échantillon = 1 ms pour des tests lisibles

const ramp = (n: number, amp = 1) => {
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) out[i] = (amp * (i + 1)) / n;
  return out;
};

const constant = (n: number, v: number) => new Float32Array(n).fill(v);

test("resolveSplice borne les plages et calcule la longueur de sortie", () => {
  const plan = resolveSplice(100, 50, SR, {
    startSec: 0.01,
    endSec: 0.05,
    srcStartSec: 0.02,
    srcEndSec: 0.04,
    fadeSec: 0,
  });
  assert.equal(plan.s0, 10);
  assert.equal(plan.s1, 50);
  assert.equal(plan.a0, 20);
  assert.equal(plan.a1, 40);
  assert.equal(plan.insertLen, 20);
  assert.equal(plan.outLen, 10 + 20 + 50); // extrait plus court que la zone
  assert.equal(plan.fStart, 0);
  assert.equal(plan.fEnd, 0);
});

test("resolveSplice refuse une zone ou un extrait vide", () => {
  assert.throws(() =>
    resolveSplice(100, 50, SR, {
      startSec: 0.05,
      endSec: 0.05,
      srcStartSec: 0,
      srcEndSec: 0.01,
    })
  );
  assert.throws(() =>
    resolveSplice(100, 50, SR, {
      startSec: 0,
      endSec: 0.01,
      srcStartSec: 0.02,
      srcEndSec: 0.02,
    })
  );
});

test("spliceChannel sans fondu remplace exactement la zone", () => {
  const base = ramp(100, 1); // 0.001 .. 1.0
  const insert = constant(20, 0.5);
  const out = spliceChannel(base, insert, SR, {
    startSec: 0.01,
    endSec: 0.05,
    srcStartSec: 0,
    srcEndSec: 0.02,
    fadeSec: 0,
  });
  assert.equal(out.length, 100 - 40 + 20);
  assert.deepEqual([...out.subarray(0, 10)], [...base.subarray(0, 10)]);
  assert.ok([...out.subarray(10, 30)].every((v) => v === 0.5));
  assert.deepEqual(
    [...out.subarray(30)],
    [...base.subarray(50)].map((v) => Math.fround(v) === v ? v : v)
  );
});

test("spliceChannel applique le gain à l'extrait", () => {
  const base = constant(100, 0.2);
  const insert = constant(10, 0.25);
  const out = spliceChannel(base, insert, SR, {
    startSec: 0.02,
    endSec: 0.04,
    srcStartSec: 0,
    srcEndSec: 0.01,
    gain: 2,
  });
  assert.ok([...out.subarray(20, 30)].every((v) => v === 0.5));
});

test("spliceChannel avec crossfade mélange les jonctions", () => {
  const base = constant(100, 1);
  const insert = constant(20, 0);
  const fadeSec = 0.01; // 10 échantillons
  const out = spliceChannel(base, insert, SR, {
    startSec: 0.02,
    endSec: 0.04,
    srcStartSec: 0,
    srcEndSec: 0.02,
    fadeSec,
  });
  assert.equal(out.length, 100); // même longueur d'extrait et de zone
  // fondu entrant : décroît de ~1 vers 0 sur [10, 20)
  const entering = [...out.subarray(10, 20)];
  for (let i = 1; i < entering.length; i++) {
    assert.ok(entering[i] < entering[i - 1], "fondu entrant décroissant");
  }
  assert.ok(Math.abs(entering[0] - 1 * (1 - 1 / 11)) < 1e-6);
  // zone centrale à 0
  assert.ok([...out.subarray(20, 30)].every((v) => v === 0));
  // fondu sortant : croît de 0 vers ~1 sur [30, 40)
  const leaving = [...out.subarray(30, 40)];
  for (let i = 1; i < leaving.length; i++) {
    assert.ok(leaving[i] > leaving[i - 1], "fondu sortant croissant");
  }
  // après la jonction, on retrouve la base
  assert.ok([...out.subarray(40)].every((v) => v === 1));
});

test("spliceChannel borne le fondu à la moitié de l'extrait", () => {
  const plan = resolveSplice(1000, 10, SR, {
    startSec: 0.1,
    endSec: 0.2,
    srcStartSec: 0,
    srcEndSec: 0.01,
    fadeSec: 0.5,
  });
  assert.equal(plan.fStart, 5);
  assert.equal(plan.fEnd, 5);
});

test("rmsOf et peakOf", () => {
  const c = constant(100, 0.5);
  assert.equal(rmsOf(c), 0.5);
  assert.equal(peakOf(c), 0.5);
  assert.equal(rmsOf(new Float32Array(100)), 0);
});

test("levelMatchGain égalise le RMS sans saturer", () => {
  const quiet = constant(100, 0.05); // RMS 0.05
  const target = constant(100, 0.4); // RMS 0.4
  const gain = levelMatchGain(quiet, rmsOf(target));
  assert.ok(Math.abs(gain - 8) < 1e-9, `gain attendu 8, obtenu ${gain}`);
  // si le gain nécessaire ferait saturer, il est borné à 0.99 / pic
  const loud = constant(100, 0.9);
  const g2 = levelMatchGain(loud, 1.0);
  assert.ok(Math.abs(g2 - 0.99 / 0.9) < 1e-6);
  // silence ou cible silencieuse : pas de gain
  assert.equal(levelMatchGain(new Float32Array(10), 0.5), 1);
  assert.equal(levelMatchGain(constant(10, 0.5), 0), 1);
});

test("encodeWav produit un en-tête RIFF/WAVE valide", async () => {
  const left = constant(100, 0.5);
  const right = constant(100, -0.5);
  const blob = encodeWav([left, right], 8000);
  assert.equal(blob.type, "audio/wav");
  const buf = new DataView(await blob.arrayBuffer());
  const str = (off: number, len: number) =>
    String.fromCharCode(...new Uint8Array(buf.buffer, off, len));
  assert.equal(str(0, 4), "RIFF");
  assert.equal(str(8, 4), "WAVE");
  assert.equal(str(12, 4), "fmt ");
  assert.equal(str(36, 4), "data");
  assert.equal(buf.getUint16(22, true), 2); // stéréo
  assert.equal(buf.getUint32(24, true), 8000); // sample rate
  assert.equal(buf.getUint32(40, true), 100 * 2 * 2); // taille data
  assert.equal(blob.size, 44 + 100 * 2 * 2);
  // échantillon stéréo 16 bits : 0.5 -> 0x3FFF, -0.5 -> -0x4000
  assert.equal(buf.getInt16(44, true), Math.trunc(0.5 * 0x7fff));
  assert.equal(buf.getInt16(46, true), Math.trunc(-0.5 * 0x8000));
});
