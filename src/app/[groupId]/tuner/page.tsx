// src/app/tuner/page.tsx — accordeur : micro (getUserMedia) -> AnalyserNode
// -> autocorrélation (src/lib/tuner.ts) -> note + cents en temps réel.

"use client";

import { useEffect, useRef, useState } from "react";
import { useI18n } from "@/lib/i18n";
import { detectPitch, freqToNote, type NoteInfo } from "@/lib/tuner";

export default function TunerPage() {
  const { t } = useI18n();
  const [listening, setListening] = useState(false);
  const [note, setNote] = useState<NoteInfo | null>(null);
  const [error, setError] = useState<string | null>(null);
  const rafRef = useRef(0);
  const streamRef = useRef<MediaStream | null>(null);

  const stop = () => {
    cancelAnimationFrame(rafRef.current);
    streamRef.current?.getTracks().forEach((tr) => tr.stop());
    streamRef.current = null;
    setListening(false);
    setNote(null);
  };

  const start = async () => {
    setError(null);
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: false, noiseSuppression: false },
      });
      streamRef.current = stream;
      const ctx = new AudioContext();
      const src = ctx.createMediaStreamSource(stream);
      const analyser = ctx.createAnalyser();
      analyser.fftSize = 4096;
      src.connect(analyser);
      const buf = new Float32Array(analyser.fftSize);
      setListening(true);
      const loop = () => {
        analyser.getFloatTimeDomainData(buf);
        const f = detectPitch(buf, ctx.sampleRate);
        setNote(f ? freqToNote(f) : null);
        rafRef.current = requestAnimationFrame(loop);
      };
      loop();
    } catch (e) {
      setError(String(e));
    }
  };

  useEffect(() => stop, []);

  const cents = note?.cents ?? 0;
  const inTune = note != null && Math.abs(cents) <= 5;

  return (
    <main className="max-w-xl mx-auto p-4 sm:p-8 space-y-6">
      <h1 className="text-3xl font-bold">🎸 {t("tuner.title")}</h1>
      {error && <p className="text-red-600">{error}</p>}

      <div className="text-center space-y-2">
        <div
          className={`text-8xl font-bold tabular-nums ${
            inTune ? "text-emerald-500" : "text-zinc-800 dark:text-zinc-100"
          }`}
        >
          {note ? `${note.name}${note.octave}` : "—"}
        </div>
        <div className="text-sm text-zinc-500">
          {note
            ? `${Math.round(note.freq * 10) / 10} Hz · ${cents >= 0 ? "+" : ""}${cents} ${t("tuner.cents")}`
            : listening
              ? t("tuner.listening")
              : t("tuner.waiting")}
        </div>
        {/* Jauge de cents */}
        <div className="relative h-3 rounded bg-zinc-200 dark:bg-zinc-800">
          <div className="absolute left-1/2 top-0 h-3 w-0.5 bg-zinc-400" />
          <div
            className={`absolute top-0 h-3 w-1.5 -ml-0.5 rounded ${
              inTune ? "bg-emerald-500" : "bg-amber-500"
            }`}
            style={{
              left: `${50 + Math.max(-50, Math.min(50, cents))}%`,
            }}
          />
        </div>
      </div>

      <button
        onClick={listening ? stop : start}
        className={`w-full rounded px-4 py-3 text-white ${
          listening ? "bg-red-600" : "bg-blue-600"
        }`}
      >
        {listening ? t("tuner.stop") : t("tuner.start")}
      </button>
    </main>
  );
}
