// src/app/metro/page.tsx — métronome WebAudio : scheduler lookahead sur
// l'horloge audio (précision ~ms), accent sur le 1er temps, tap tempo.

"use client";

import {  } from "@/lib/group";
import { useEffect, useRef, useState } from "react";
import { useI18n } from "@/lib/i18n";
import { beatIntervalMs, bpmFromTaps, isAccent } from "@/lib/metro";

export default function MetroPage() {
  const { t } = useI18n();
  const [bpm, setBpm] = useState(100);
  const [beatsPerBar, setBeatsPerBar] = useState(4);
  const [playing, setPlaying] = useState(false);
  const [currentBeat, setCurrentBeat] = useState(-1);
  const [taps, setTaps] = useState<number[]>([]);

  const ctxRef = useRef<AudioContext | null>(null);
  const stateRef = useRef({
    playing: false,
    bpm,
    beatsPerBar,
    nextBeatTime: 0,
    beatIndex: 0,
    timer: 0 as unknown as ReturnType<typeof setInterval>,
  });
  useEffect(() => {
    stateRef.current.bpm = bpm;
    stateRef.current.beatsPerBar = beatsPerBar;
  }, [bpm, beatsPerBar]);

  const click = (time: number, accent: boolean) => {
    const ctx = ctxRef.current;
    if (!ctx) return;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = "square";
    osc.frequency.value = accent ? 1200 : 800;
    gain.gain.setValueAtTime(accent ? 0.25 : 0.15, time);
    gain.gain.exponentialRampToValueAtTime(0.001, time + 0.06);
    osc.connect(gain).connect(ctx.destination);
    osc.start(time);
    osc.stop(time + 0.07);
  };

  const start = () => {
    if (!ctxRef.current) {
      ctxRef.current = new AudioContext();
    }
    const ctx = ctxRef.current;
    if (ctx.state === "suspended") void ctx.resume();
    const st = stateRef.current;
    st.playing = true;
    st.beatIndex = 0;
    st.nextBeatTime = ctx.currentTime + 0.05;
    setPlaying(true);
    setCurrentBeat(0);
    // Lookahead 100 ms, tick toutes les 25 ms.
    st.timer = setInterval(() => {
      const s = stateRef.current;
      while (s.nextBeatTime < ctx.currentTime + 0.1) {
        const accent = isAccent(s.beatIndex, s.beatsPerBar);
        click(s.nextBeatTime, accent);
        const idx = s.beatIndex;
        // Affiche le temps courant (peut être en avance sur l'audio de 100 ms max).
        setTimeout(
          () => {
            if (stateRef.current.playing) setCurrentBeat(idx);
          },
          Math.max(0, (s.nextBeatTime - ctx.currentTime) * 1000)
        );
        s.nextBeatTime += beatIntervalMs(s.bpm) / 1000;
        s.beatIndex++;
      }
    }, 25);
  };

  const stop = () => {
    const st = stateRef.current;
    st.playing = false;
    clearInterval(st.timer);
    setPlaying(false);
    setCurrentBeat(-1);
  };

  useEffect(() => stop, []);

  const tap = () => {
    const now = performance.now();
    const next = [...taps, now].slice(-8);
    setTaps(next);
    const est = bpmFromTaps(next);
    if (est) setBpm(est);
  };

  const inputCls = "rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700";

  return (
    <main className="max-w-xl mx-auto p-4 sm:p-8 space-y-6">
      <h1 className="text-3xl font-bold">🎵 {t("metro.title")}</h1>

      <div className="text-center">
        <div className="text-7xl font-bold tabular-nums">{bpm}</div>
        <div className="text-sm text-zinc-500">{t("metro.bpm")}</div>
      </div>

      <input
        type="range"
        min={30}
        max={300}
        value={bpm}
        onChange={(e) => setBpm(Number(e.target.value))}
        className="w-full"
      />
      <div className="flex gap-2 items-center">
        <button
          onClick={() => setBpm((b) => Math.max(30, b - 1))}
          className="rounded border px-3 py-1 dark:border-zinc-700"
        >
          −1
        </button>
        <input
          type="number"
          min={30}
          max={300}
          value={bpm}
          onChange={(e) => {
            const v = Number(e.target.value);
            if (v >= 30 && v <= 300) setBpm(v);
          }}
          className={`${inputCls} w-24 text-center`}
        />
        <button
          onClick={() => setBpm((b) => Math.min(300, b + 1))}
          className="rounded border px-3 py-1 dark:border-zinc-700"
        >
          +1
        </button>
        <select
          value={beatsPerBar}
          onChange={(e) => setBeatsPerBar(Number(e.target.value))}
          className={`${inputCls} ml-auto`}
          title={t("metro.beatsPerBar")}
        >
          {[2, 3, 4, 5, 6, 7, 8].map((n) => (
            <option key={n} value={n}>
              {n}/4
            </option>
          ))}
        </select>
      </div>

      {/* Indicateur de temps */}
      <div className="flex justify-center gap-2">
        {Array.from({ length: beatsPerBar }).map((_, i) => (
          <div
            key={i}
            className={`h-4 w-4 rounded-full ${
              playing && currentBeat % beatsPerBar === i
                ? i === 0
                  ? "bg-red-500"
                  : "bg-blue-500"
                : "bg-zinc-300 dark:bg-zinc-700"
            }`}
          />
        ))}
      </div>

      <div className="flex gap-2">
        <button
          onClick={playing ? stop : start}
          className={`flex-1 rounded px-4 py-3 text-white ${
            playing ? "bg-red-600" : "bg-blue-600"
          }`}
        >
          {playing ? t("metro.stop") : t("metro.start")}
        </button>
        <button
          onClick={tap}
          className="rounded border px-4 py-3 dark:border-zinc-700"
        >
          {t("metro.tap")}
        </button>
      </div>
    </main>
  );
}
