// src/app/edit/page.tsx

"use client";

import { useGroup } from "@/lib/groupContext";

import { from } from "@/lib/group";
import { useEffect, useMemo, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import GLink from "@/components/GLink";
import { trackSignedUrl } from "@/lib/supabase";
import { uploadTrack } from "@/lib/trackUpload";
import { fmt, frDate, slugify } from "@/lib/format";
import { measureRangeToSeconds } from "@/lib/tempo";
import { Track, TRACK_STATUSES } from "@/lib/types";
import {
  audioBufferToWavBlob,
  levelMatchGain,
  resolveSplice,
  rmsOf,
  spliceChannel,
} from "@/lib/audioEdit";

export default function EditPage() {
  const { gpath: gp } = useGroup();
  const router = useRouter();

  const [tracks, setTracks] = useState<Track[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);

  const [baseId, setBaseId] = useState("");
  const [srcId, setSrcId] = useState("");

  // Plages en mesures (1-based) ; en secondes si le tempo est inconnu
  const [baseStartBar, setBaseStartBar] = useState("1");
  const [baseEndBar, setBaseEndBar] = useState("8");
  const [srcStartBar, setSrcStartBar] = useState("1");
  const [srcEndBar, setSrcEndBar] = useState("8");
  const [baseStartSec, setBaseStartSec] = useState("0");
  const [baseEndSec, setBaseEndSec] = useState("10");
  const [srcStartSec, setSrcStartSec] = useState("0");
  const [srcEndSec, setSrcEndSec] = useState("10");

  const [fadeSec, setFadeSec] = useState("0.1");
  const [matchLevel, setMatchLevel] = useState(true);
  const [status, setStatus] = useState("draft");

  const [rendering, setRendering] = useState(false);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState(0);
  const [error, setError] = useState<string | null>(null);
  const [resultUrl, setResultUrl] = useState<string | null>(null);
  const [resultBlob, setResultBlob] = useState<Blob | null>(null);
  const [resultDuration, setResultDuration] = useState<number | null>(null);
  const resultUrlRef = useRef<string | null>(null);

  useEffect(() => {
    from("tracks")
      .select("id, title, recording_date, file_url, status, version_label, duration, tempo_bpm, offset_sec, beats_per_bar, structure")
      .order("recording_date", { ascending: false })
      .then(({ data, error }) => {
        if (error) setLoadError(error.message);
        else setTracks((data as Track[]) || []);
        setLoading(false);
      });
  }, []);

  // Pré-sélection via ?base=<id> (bouton "Éditer" de la page morceau)
  useEffect(() => {
    const base = new URLSearchParams(window.location.search).get("base");
    // eslint-disable-next-line react-hooks/set-state-in-effect
    if (base) setBaseId(base);
  }, []);

  const base = tracks.find((t) => t.id === baseId) ?? null;
  const src = tracks.find((t) => t.id === srcId) ?? null;

  // Source par défaut : dernière version du même titre que la base
  useEffect(() => {
    if (srcId || !baseId || !tracks.length) return;
    const sameTitle = tracks.filter((t) => t.title === base?.title);
    const fallback = sameTitle[0] ?? tracks[0];
    // eslint-disable-next-line react-hooks/set-state-in-effect
    if (fallback && fallback.id !== baseId) setSrcId(fallback.id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [baseId, tracks]);

  const titles = useMemo(
    () => [...new Set(tracks.map((t) => t.title))].sort((a, b) => a.localeCompare(b)),
    [tracks]
  );

  const rangeOf = (
    track: Track | null,
    startBar: string,
    endBar: string,
    startSec: string,
    endSec: string
  ): { startSec: number; endSec: number } | null => {
    if (!track) return null;
    if (track.tempo_bpm && track.tempo_bpm > 0) {
      const s = Number(startBar);
      const e = Number(endBar);
      if (!Number.isFinite(s) || !Number.isFinite(e) || s < 1 || e < s) return null;
      return measureRangeToSeconds(
        s,
        e,
        track.tempo_bpm,
        track.offset_sec ?? 0,
        track.beats_per_bar ?? 4
      );
    }
    const s = Number(startSec);
    const e = Number(endSec);
    if (!Number.isFinite(s) || !Number.isFinite(e) || s < 0 || e <= s) return null;
    return { startSec: s, endSec: e };
  };

  const baseRange = rangeOf(base, baseStartBar, baseEndBar, baseStartSec, baseEndSec);
  const srcRange = rangeOf(src, srcStartBar, srcEndBar, srcStartSec, srcEndSec);

  const barLabel = (track: Track | null, startBar: string, endBar: string, startSec: string, endSec: string) => {
    if (!track) return "";
    if (track.tempo_bpm && track.tempo_bpm > 0) return `M${startBar}–M${endBar}`;
    return `${startSec}s–${endSec}s`;
  };

  const setResult = (b: Blob | null, url: string | null, dur: number | null) => {
    if (resultUrlRef.current) URL.revokeObjectURL(resultUrlRef.current);
    resultUrlRef.current = url;
    setResultBlob(b);
    setResultUrl(url);
    setResultDuration(dur);
  };

  const decodeFile = async (ctx: AudioContext, fileUrl: string) => {
    const url = await trackSignedUrl(fileUrl);
    const res = await fetch(url);
    if (!res.ok) throw new Error(`Téléchargement impossible (HTTP ${res.status}).`);
    return ctx.decodeAudioData(await res.arrayBuffer());
  };

  const render = async () => {
    setError(null);
    if (!base || !src || !baseRange || !srcRange) {
      setError("Choisis un morceau de base, un enregistrement source et des plages valides.");
      return;
    }
    setRendering(true);
    try {
      const Ctx =
        window.AudioContext ||
        (window as unknown as { webkitAudioContext?: typeof AudioContext })
          .webkitAudioContext;
      if (!Ctx) throw new Error("Web Audio non supporté sur ce navigateur.");
      const ctx = new Ctx();
      try {
        // decodeAudioData rééchantillonne les deux fichiers au sampleRate du contexte
        const [baseBuf, srcBuf] = await Promise.all([
          decodeFile(ctx, base.file_url),
          decodeFile(ctx, src.file_url),
        ]);
        const sr = baseBuf.sampleRate;
        const plan = resolveSplice(baseBuf.length, srcBuf.length, sr, {
          startSec: baseRange.startSec,
          endSec: baseRange.endSec,
          srcStartSec: srcRange.startSec,
          srcEndSec: srcRange.endSec,
          fadeSec: Number(fadeSec) || 0,
        });

        const nCh = baseBuf.numberOfChannels;
        const channels: Float32Array<ArrayBuffer>[] = [];
        for (let c = 0; c < nCh; c++) {
          const baseCh = baseBuf.getChannelData(c);
          const srcCh = srcBuf.getChannelData(Math.min(c, srcBuf.numberOfChannels - 1));
          const gain = matchLevel
            ? levelMatchGain(
                srcCh.subarray(plan.a0, plan.a1),
                rmsOf(baseCh, plan.s0, plan.s1)
              )
            : 1;
          channels.push(
            spliceChannel(baseCh, srcCh, sr, {
              startSec: baseRange.startSec,
              endSec: baseRange.endSec,
              srcStartSec: srcRange.startSec,
              srcEndSec: srcRange.endSec,
              fadeSec: Number(fadeSec) || 0,
              gain,
            })
          );
        }

        const outBuf = ctx.createBuffer(nCh, plan.outLen, sr);
        channels.forEach((ch, c) => outBuf.copyToChannel(ch, c));
        const wav = audioBufferToWavBlob(outBuf);
        setResult(wav, URL.createObjectURL(wav), plan.outLen / sr);
      } finally {
        void ctx.close?.();
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setRendering(false);
    }
  };

  const save = async () => {
    if (!base || !resultBlob || !resultDuration) {
      setError("Génère d'abord le montage à enregistrer.");
      return;
    }
    setBusy(true);
    setError(null);
    setProgress(0);
    const srcLabel = src
      ? src.version_label || frDate(src.recording_date)
      : "source";
    const zone = barLabel(base, baseStartBar, baseEndBar, baseStartSec, baseEndSec);
    const err = await uploadTrack(
      {
        file: resultBlob,
        fileName: `${slugify(base.title)}-edit.wav`,
        contentType: "audio/wav",
        title: base.title,
        recordingDate: new Date().toISOString().slice(0, 10),
        status,
        versionLabel: `edit ${srcLabel} (${zone})`,
        duration: resultDuration,
        tempoBpm: base.tempo_bpm ?? null,
        offsetSec: base.offset_sec ?? 0,
        beatsPerBar: base.beats_per_bar ?? 4,
        structure: base.structure ?? [],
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

  const renderRangeInputs = (
    track: Track | null,
    startBar: string,
    setStartBar: (v: string) => void,
    endBar: string,
    setEndBar: (v: string) => void,
    startSec: string,
    setStartSec: (v: string) => void,
    endSec: string,
    setEndSec: (v: string) => void,
    range: { startSec: number; endSec: number } | null,
    prefix: string
  ) => (
    <div className="space-y-1">
      {track?.tempo_bpm && track.tempo_bpm > 0 ? (
        <div className="flex items-end gap-2">
          <div>
            <label className="block text-xs text-zinc-500" htmlFor={`${prefix}-start-bar`}>
              Mesure de début
            </label>
            <input
              id={`${prefix}-start-bar`}
              type="number"
              min="1"
              value={startBar}
              onChange={(e) => setStartBar(e.target.value)}
              className="mt-1 w-24 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
            />
          </div>
          <div>
            <label className="block text-xs text-zinc-500" htmlFor={`${prefix}-end-bar`}>
              Mesure de fin (exclue)
            </label>
            <input
              id={`${prefix}-end-bar`}
              type="number"
              min="2"
              value={endBar}
              onChange={(e) => setEndBar(e.target.value)}
              className="mt-1 w-24 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
            />
          </div>
          {range && (
            <span className="pb-1.5 text-xs text-zinc-500">
              ≈ {fmt(range.startSec)} – {fmt(range.endSec)}
            </span>
          )}
        </div>
      ) : (
        <div className="flex items-end gap-2">
          <div>
            <label className="block text-xs text-zinc-500" htmlFor={`${prefix}-start-sec`}>
              Début (s)
            </label>
            <input
              id={`${prefix}-start-sec`}
              type="number"
              min="0"
              step="0.1"
              value={startSec}
              onChange={(e) => setStartSec(e.target.value)}
              className="mt-1 w-24 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
            />
          </div>
          <div>
            <label className="block text-xs text-zinc-500" htmlFor={`${prefix}-end-sec`}>
              Fin (s)
            </label>
            <input
              id={`${prefix}-end-sec`}
              type="number"
              min="0"
              step="0.1"
              value={endSec}
              onChange={(e) => setEndSec(e.target.value)}
              className="mt-1 w-24 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
            />
          </div>
        </div>
      )}
      {track && !(track.tempo_bpm && track.tempo_bpm > 0) && (
        <p className="text-xs text-amber-600">
          Pas de tempo renseigné sur ce morceau : plages en secondes.
        </p>
      )}
    </div>
  );

  const trackSelect = (
    id: string,
    setId: (v: string) => void,
    label: string,
    htmlFor: string
  ) => (
    <div>
      <label className="block text-sm font-medium" htmlFor={htmlFor}>
        {label}
      </label>
      <select
        id={htmlFor}
        value={id}
        onChange={(e) => setId(e.target.value)}
        className="mt-1 w-full rounded border p-2 bg-white dark:bg-zinc-900"
      >
        <option value="">— choisir —</option>
        {titles.map((t) => (
          <optgroup key={t} label={t}>
            {tracks
              .filter((tr) => tr.title === t)
              .map((tr) => (
                <option key={tr.id} value={tr.id}>
                  {frDate(tr.recording_date)}
                  {tr.version_label ? ` · ${tr.version_label}` : ""}
                </option>
              ))}
          </optgroup>
        ))}
      </select>
    </div>
  );

  return (
    <main className="max-w-xl mx-auto p-4 sm:p-8 space-y-4">
      <h1 className="text-2xl font-bold">Éditer un morceau</h1>
      <p className="text-sm text-zinc-500">
        Remplace une section du morceau de base par un extrait d&apos;un autre
        enregistrement, puis enregistre le résultat comme une nouvelle version
        (sous-version de l&apos;enregistrement source).
      </p>

      {loading && <p className="text-sm text-zinc-500">Chargement des morceaux…</p>}
      {loadError && <p className="text-red-600">{loadError}</p>}

      {!loading && (
        <div className="space-y-4">
          {trackSelect(baseId, setBaseId, "Morceau de base", "base")}
          {trackSelect(srcId, setSrcId, "Nouvel enregistrement (source de l'extrait)", "src")}

          <div className="rounded-lg border p-3 space-y-3 dark:border-zinc-800">
            <p className="text-sm font-medium">Zone à remplacer dans la base</p>
            {renderRangeInputs(
              base,
              baseStartBar,
              setBaseStartBar,
              baseEndBar,
              setBaseEndBar,
              baseStartSec,
              setBaseStartSec,
              baseEndSec,
              setBaseEndSec,
              baseRange,
              "base"
            )}
          </div>

          <div className="rounded-lg border p-3 space-y-3 dark:border-zinc-800">
            <p className="text-sm font-medium">Extrait à copier depuis la source</p>
            {renderRangeInputs(
              src,
              srcStartBar,
              setSrcStartBar,
              srcEndBar,
              setSrcEndBar,
              srcStartSec,
              setSrcStartSec,
              srcEndSec,
              setSrcEndSec,
              srcRange,
              "src"
            )}
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium" htmlFor="fade">
                Raccord doux (crossfade, s) — 0 = coupe sèche
              </label>
              <input
                id="fade"
                type="number"
                min="0"
                max="2"
                step="0.05"
                value={fadeSec}
                onChange={(e) => setFadeSec(e.target.value)}
                className="mt-1 w-full rounded border p-2"
              />
            </div>
            <div>
              <label className="block text-sm font-medium" htmlFor="status">
                Statut de la version créée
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
          </div>

          <label className="flex items-center gap-2 text-sm">
            <input
              type="checkbox"
              checked={matchLevel}
              onChange={(e) => setMatchLevel(e.target.checked)}
            />
            Égaliser automatiquement les niveaux (RMS) de l&apos;extrait sur la
            zone remplacée
          </label>

          <div className="flex gap-3">
            <button
              onClick={render}
              disabled={rendering || !baseId || !srcId}
              className="rounded bg-indigo-600 px-4 py-2 text-white disabled:opacity-50"
            >
              {rendering ? "Montage…" : "Générer le montage"}
            </button>
            {resultUrl && (
              <button
                onClick={save}
                disabled={busy}
                className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
              >
                {busy ? "Envoi…" : "Enregistrer comme version"}
              </button>
            )}
          </div>

          {baseRange && srcRange && (
            <p className="text-xs text-zinc-500">
              Remplacement de {barLabel(base, baseStartBar, baseEndBar, baseStartSec, baseEndSec)} dans « {base?.title} »
              par {barLabel(src, srcStartBar, srcEndBar, srcStartSec, srcEndSec)} de « {src?.title} »
              {Math.abs(srcRange.endSec - srcRange.startSec - (baseRange.endSec - baseRange.startSec)) > 0.01 &&
                " — la durée de l'extrait diffère de la zone : les sections après la zone seront décalées."}
            </p>
          )}

          {resultUrl && (
            <div className="space-y-1">
              <p className="text-sm font-medium">
                Résultat {resultDuration ? `· ${fmt(resultDuration)}` : ""}
              </p>
              <audio controls src={resultUrl} className="w-full" />
            </div>
          )}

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

          {error && <p className="text-red-600">{error}</p>}
        </div>
      )}

      <div>
        <GLink href="/" className="rounded border px-4 py-2 text-sm">
          Annuler
        </GLink>
      </div>
    </main>
  );
}
