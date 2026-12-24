// src/app/record/page.tsx

"use client";

import { useGroup } from "@/lib/groupContext";

import { from } from "@/lib/group";
import { useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import GLink from "@/components/GLink";

import { uploadTrack } from "@/lib/trackUpload";
import { fmtDuration } from "@/lib/format";
import { TRACK_STATUSES } from "@/lib/types";

type RecState = "idle" | "recording" | "stopped";

const MIME_CANDIDATES = [
  "audio/webm;codecs=opus",
  "audio/webm",
  "audio/mp4",
  "audio/ogg;codecs=opus",
];

const extFor = (mime: string) =>
  mime.includes("mp4") ? "mp4" : mime.includes("ogg") ? "ogg" : "webm";

export default function RecordPage() {
  const { gpath: gp } = useGroup();
  const router = useRouter();

  const [state, setState] = useState<RecState>("idle");
  const [error, setError] = useState<string | null>(null);
  const [elapsed, setElapsed] = useState(0);
  const [blob, setBlob] = useState<Blob | null>(null);
  const [previewUrl, setPreviewUrl] = useState<string | null>(null);
  const [durationSec, setDurationSec] = useState<number | null>(null);
  const [wakeActive, setWakeActive] = useState(false);

  const [title, setTitle] = useState("");
  const [date, setDate] = useState(() => new Date().toISOString().slice(0, 10));
  const [versionLabel, setVersionLabel] = useState("");
  const [status, setStatus] = useState("draft");
  const [titles, setTitles] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState(0);

  const recorderRef = useRef<MediaRecorder | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const chunksRef = useRef<Blob[]>([]);
  const timerRef = useRef<number | null>(null);
  const wakeRef = useRef<WakeLockSentinel | null>(null);

  useEffect(() => {
    from("tracks")
      .select("title")
      .then(({ data }) => {
        if (data) setTitles([...new Set(data.map((t) => t.title))].sort());
      });
  }, []);

  const requestWake = async () => {
    try {
      if ("wakeLock" in navigator) {
        wakeRef.current = await navigator.wakeLock.request("screen");
        setWakeActive(true);
        wakeRef.current.addEventListener("release", () => setWakeActive(false));
      }
    } catch {
      // wake lock non supporté : l'enregistrement continue quand même
      // sur la plupart des navigateurs mobiles même écran éteint
    }
  };

  const releaseWake = () => {
    wakeRef.current?.release().catch(() => {});
    wakeRef.current = null;
    setWakeActive(false);
  };

  // Si l'écran se rallume pendant l'enregistrement, on re-demande le wake
  // lock (perdu quand l'écran s'est éteint malgré tout).
  useEffect(() => {
    const onVis = () => {
      if (state === "recording" && document.visibilityState === "visible") {
        void requestWake();
      }
    };
    document.addEventListener("visibilitychange", onVis);
    return () => document.removeEventListener("visibilitychange", onVis);
  }, [state]);

  useEffect(() => {
    return () => {
      if (timerRef.current) window.clearInterval(timerRef.current);
      streamRef.current?.getTracks().forEach((t) => t.stop());
      releaseWake();
      if (previewUrl) URL.revokeObjectURL(previewUrl);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const start = async () => {
    setError(null);
    if (!navigator.mediaDevices?.getUserMedia) {
      setError("L'enregistrement micro n'est pas disponible sur ce navigateur.");
      return;
    }
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      streamRef.current = stream;
      const mime = MIME_CANDIDATES.find((m) => MediaRecorder.isTypeSupported(m)) ?? "";
      const rec = new MediaRecorder(stream, mime ? { mimeType: mime } : undefined);
      chunksRef.current = [];
      rec.ondataavailable = (e) => {
        if (e.data.size > 0) chunksRef.current.push(e.data);
      };
      rec.onstop = () => {
        const b = new Blob(chunksRef.current, {
          type: rec.mimeType || "audio/webm",
        });
        setBlob(b);
        const url = URL.createObjectURL(b);
        setPreviewUrl(url);
        const audio = new Audio(url);
        audio.onloadedmetadata = () => setDurationSec(audio.duration);
        if (timerRef.current) window.clearInterval(timerRef.current);
        releaseWake();
        stream.getTracks().forEach((t) => t.stop());
        setState("stopped");
      };
      recorderRef.current = rec;
      // chunks toutes les secondes : robuste si le navigateur ralentit la page
      rec.start(1000);
      setElapsed(0);
      setBlob(null);
      setDurationSec(null);
      setState("recording");
      timerRef.current = window.setInterval(() => setElapsed((e) => e + 1), 1000);
      await requestWake();
    } catch {
      setError("Impossible d'accéder au micro (permission refusée ?).");
    }
  };

  const stop = () => {
    if (recorderRef.current?.state === "recording") recorderRef.current.stop();
  };

  const reset = () => {
    if (previewUrl) URL.revokeObjectURL(previewUrl);
    setPreviewUrl(null);
    setBlob(null);
    setDurationSec(null);
    setElapsed(0);
    setState("idle");
  };

  const save = async () => {
    if (!blob || !title || !date) {
      setError("Titre et date requis.");
      return;
    }
    setBusy(true);
    setError(null);
    setProgress(0);
    const err = await uploadTrack(
      {
        file: blob,
        fileName: `enregistrement-${date}.${extFor(blob.type)}`,
        contentType: blob.type || "audio/webm",
        title,
        recordingDate: date,
        status,
        versionLabel,
        duration: durationSec,
      },
      setProgress
    );
    if (err) {
      setError(err);
      setBusy(false);
      return;
    }
    setBusy(false);
    router.push(gp("/"));
  };

  return (
    <main className="max-w-xl mx-auto p-4 sm:p-8 space-y-4">
      <h1 className="text-2xl font-bold">Enregistrer un morceau</h1>

      <div className="flex items-center gap-3">
        {state === "idle" && (
          <button
            onClick={start}
            className="rounded bg-red-600 px-4 py-2 text-white hover:bg-red-700"
          >
            ● Démarrer l&apos;enregistrement
          </button>
        )}
        {state === "recording" && (
          <>
            <button
              onClick={stop}
              className="rounded bg-zinc-800 px-4 py-2 text-white hover:bg-zinc-700"
            >
              ■ Arrêter
            </button>
            <span className="font-mono text-lg tabular-nums">
              {fmtDuration(elapsed)}
            </span>
            <span className="relative flex h-3 w-3">
              <span className="absolute inline-flex h-full w-full animate-ping rounded-full bg-red-500 opacity-60" />
              <span className="relative inline-flex h-3 w-3 rounded-full bg-red-600" />
            </span>
          </>
        )}
        {state === "stopped" && (
          <>
            <span className="text-sm text-zinc-500">
              Enregistré · {fmtDuration(durationSec ?? elapsed)}
            </span>
            <button
              onClick={reset}
              className="rounded border px-3 py-1.5 text-sm"
            >
              Refaire un take
            </button>
          </>
        )}
      </div>

      <p className="text-xs text-zinc-500">
        {state === "recording"
          ? wakeActive
            ? "Écran verrouillé allumé pendant l'enregistrement ; le micro continue même si l'écran s'éteint."
            : "Sur la plupart des mobiles, l'enregistrement continue même quand l'écran est éteint."
          : "Le micro enregistre directement un nouveau morceau (ou une nouvelle version)."}
      </p>

      {previewUrl && state === "stopped" && (
        <audio controls src={previewUrl} className="w-full" />
      )}

      {state === "stopped" && (
        <div className="space-y-4 rounded-lg border p-4 dark:border-zinc-800">
          <div>
            <label className="block text-sm font-medium" htmlFor="title">
              Titre du morceau
            </label>
            <input
              id="title"
              list="existing-titles"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              className="mt-1 w-full rounded border p-2"
              placeholder="ex. Corbo-rageux"
            />
            <datalist id="existing-titles">
              {titles.map((t) => (
                <option key={t} value={t} />
              ))}
            </datalist>
            <p className="mt-1 text-xs text-zinc-500">
              Choisis un titre existant pour ajouter une version du même morceau.
            </p>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium" htmlFor="date">
                Date d&apos;enregistrement
              </label>
              <input
                id="date"
                type="date"
                value={date}
                onChange={(e) => setDate(e.target.value)}
                className="mt-1 w-full rounded border p-2"
              />
            </div>
            <div>
              <label className="block text-sm font-medium" htmlFor="version">
                Libellé de version (optionnel)
              </label>
              <input
                id="version"
                value={versionLabel}
                onChange={(e) => setVersionLabel(e.target.value)}
                className="mt-1 w-full rounded border p-2"
                placeholder="ex. v2, répète, démo"
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium" htmlFor="status">
              Statut
            </label>
            <select
              id="status"
              value={status}
              onChange={(e) => setStatus(e.target.value)}
              className="mt-1 w-full rounded border p-2 bg-white dark:bg-zinc-900"
            >
              {TRACK_STATUSES.map((s) => (
                <option key={s.value} value={s.value}>
                  {s.label}
                </option>
              ))}
            </select>
          </div>

          {busy && (
            <div className="space-y-1">
              <div className="h-2 w-full overflow-hidden rounded bg-zinc-200 dark:bg-zinc-800">
                <div
                  className="h-full bg-blue-600 transition-all"
                  style={{ width: `${progress}%` }}
                />
              </div>
              <p className="text-xs text-zinc-500">Envoi… {progress}%</p>
            </div>
          )}

          <div className="flex gap-3">
            <button
              onClick={save}
              disabled={busy || !blob || !title || !date}
              className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
            >
              {busy ? "Envoi…" : "Enregistrer le morceau"}
            </button>
          </div>
        </div>
      )}

      {error && <p className="text-red-600">{error}</p>}

      <div>
        <GLink href="/" className="rounded border px-4 py-2 text-sm">
          Annuler
        </GLink>
      </div>
    </main>
  );
}
