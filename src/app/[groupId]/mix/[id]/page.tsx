// src/app/mix/[id]/page.tsx — éditeur de mix multipiste (miroir web de
// l'app mobile) : pistes empilées, clips déplaçables/éditables, volume/pan,
// mute/solo, EQ 3 bandes + passe-haut (M2), aperçu du rendu, téléchargement
// WAV et publication en sous-version du morceau. Rendu = src/lib/mix.ts.

"use client";

import { from, groupPayload } from "@/lib/group";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useParams, useRouter } from "next/navigation";
import GLink from "@/components/GLink";
import { supabase, trackSignedUrl } from "@/lib/supabase";
import { uploadTrack } from "@/lib/trackUpload";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import {
  mixToWav,
  type MixClipInput,
  type MixTrackInput,
  type TrackFx,
  type WavData,
} from "@/lib/mix";

const PX_PER_SEC = 30;
const SR = 44100;

type ClipRow = {
  id: string;
  track_id: string;
  source_track_id: string | null;
  file_url: string | null;
  start_sec: number;
  offset_sec: number;
  fade_in: number;
  fade_out: number;
};

type FxRow = { params: Partial<TrackFx> | null } | null;

type TrackRow = {
  id: string;
  project_id: string;
  label: string;
  order: number;
  muted: boolean;
  solo: boolean;
  volume: number;
  pan: number;
  clips: ClipRow[];
  auto: { param: string; t_sec: number; value: number }[];
  fx: TrackFx;
};

type Project = {
  id: string;
  track_id: string;
  name: string;
  tracks: TrackRow[];
};

type Version = { id: string; recording_date: string; version_label: string | null; file_url: string; duration: number | null };

const fxFromRow = (fx: FxRow): TrackFx => ({
  lowDb: Number(fx?.params?.lowDb ?? 0),
  midDb: Number(fx?.params?.midDb ?? 0),
  highDb: Number(fx?.params?.highDb ?? 0),
  highPassHz: Number(fx?.params?.highPassHz ?? 0),
});

export default function MixPage() {
  const { t } = useI18n();
  const { gpath: gp } = useGroup();
  const router = useRouter();
  const { id } = useParams<{ id: string }>();

  const [project, setProject] = useState<Project | null>(null);
  const [sourceTrack, setSourceTrack] = useState<{ id: string; title: string } | null>(null);
  const [versions, setVersions] = useState<Version[]>([]);
  const [selectedTrackId, setSelectedTrackId] = useState<string | null>(null);
  const [editingClip, setEditingClip] = useState<ClipRow | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [info, setInfo] = useState<string | null>(null);
  const [rendering, setRendering] = useState(false);
  const [previewUrl, setPreviewUrl] = useState<string | null>(null);
  const audioCtxRef = useRef<AudioContext | null>(null);
  const wavCacheRef = useRef<Map<string, WavData>>(new Map());

  const load = useCallback(async () => {
    const { data, error: e } = await from("mix_projects")
      .select(
        "id, track_id, name, tracks:mix_tracks(*, clips:mix_clips(*), auto:mix_automation(*), fx:mix_fx(params))"
      )
      .eq("id", id)
      .single();
    if (e) {
      setError(String(e.message ?? e));
      return;
    }
    const row = data as unknown as {
      id: string;
      track_id: string;
      name: string;
      tracks: (Omit<TrackRow, "clips" | "auto" | "fx"> & {
        clips: ClipRow[];
        auto: { param: string; t_sec: number; value: number }[];
        fx: FxRow;
      })[];
    };
    const tracks: TrackRow[] = (row.tracks ?? [])
      .map((tr) => ({
        ...tr,
        clips: [...(tr.clips ?? [])].sort((a, b) => a.start_sec - b.start_sec),
        fx: fxFromRow(tr.fx),
      }))
      .sort((a, b) => a.order - b.order);
    setProject({ id: row.id, track_id: row.track_id, name: row.name, tracks });
    const { data: st } = await from("tracks")
      .select("id, title")
      .eq("id", row.track_id)
      .single();
    if (st) setSourceTrack(st as { id: string; title: string });
  }, [id]);

  const loadVersions = useCallback(async () => {
    if (!sourceTrack) return;
    const { data } = await from("tracks")
      .select("id, recording_date, version_label, file_url, duration")
      .eq("title", sourceTrack.title)
      .order("recording_date", { ascending: false });
    setVersions((data ?? []) as Version[]);
  }, [sourceTrack]);

  useEffect(() => {
    queueMicrotask(load);
  }, [load]);
  useEffect(() => {
    queueMicrotask(loadVersions);
  }, [loadVersions]);

  // Realtime sur les 4 tables du mix
  useEffect(() => {
    const ch = supabase
      .channel(`mix-${id}`)
      .on("postgres_changes", { event: "*", schema: "public", table: "mix_tracks" }, () => load())
      .on("postgres_changes", { event: "*", schema: "public", table: "mix_clips" }, () => load())
      .on("postgres_changes", { event: "*", schema: "public", table: "mix_automation" }, () => load())
      .on("postgres_changes", { event: "*", schema: "public", table: "mix_fx" }, () => load())
      .subscribe();
    return () => {
      supabase.removeChannel(ch);
    };
  }, [id, load]);

  const clipDurOf = (c: ClipRow): number => {
    const v = versions.find((x) => x.id === c.source_track_id);
    const d = v?.duration;
    if (!d || d <= 0) return 60;
    return Math.max(0.1, d - c.offset_sec);
  };

  const totalSec = useMemo(() => {
    let max = 10;
    for (const tr of project?.tracks ?? []) {
      for (const c of tr.clips) {
        const v = versions.find((x) => x.id === c.source_track_id);
        const d = v?.duration;
        const dur = !d || d <= 0 ? 60 : Math.max(0.1, d - c.offset_sec);
        const end = c.start_sec + dur;
        if (end > max) max = end;
      }
    }
    return max;
  }, [project, versions]);

  const saveTrack = async (tr: TrackRow) => {
    await from("mix_tracks").upsert({
      id: tr.id,
      project_id: tr.project_id,
      label: tr.label,
      order: tr.order,
      muted: tr.muted,
      solo: tr.solo,
      volume: tr.volume,
      pan: tr.pan,
    });
  };

  const saveFx = async (trackId: string, fx: TrackFx) => {
    await from("mix_fx").upsert({ track_id: trackId, params: fx });
  };

  const addTrack = async () => {
    if (!project) return;
    const label = t("mix.trackLabel", { n: project.tracks.length + 1 });
    await from("mix_tracks").insert(groupPayload("mix_tracks", {
      project_id: project.id,
      label,
      order: project.tracks.length,
    }));
    await load();
  };

  const deleteTrack = async (trackId: string) => {
    await from("mix_tracks").delete().eq("id", trackId);
    if (selectedTrackId === trackId) setSelectedTrackId(null);
    await load();
  };

  const deleteProject = async () => {
    if (!project || !sourceTrack) return;
    if (!window.confirm(t("mix.deleteProject"))) return;
    await from("mix_projects").delete().eq("id", project.id);
    router.push(gp(`/tracks/${sourceTrack.id}`));
  };

  const addClip = async (tr: TrackRow) => {
    if (versions.length === 0) return;
    const pick = window.prompt(
      versions.map((v, i) => `${i + 1}. ${v.version_label ?? "v"} — ${v.recording_date}`).join("\n") +
        `\n\n${t("mix.clipFrom")} (1-${versions.length})`
    );
    const idx = Number(pick) - 1;
    if (!Number.isInteger(idx) || idx < 0 || idx >= versions.length) return;
    const v = versions[idx];
    const start = tr.clips.reduce((m, c) => Math.max(m, c.start_sec + clipDurOf(c)), 0);
    await from("mix_clips").insert(groupPayload("mix_clips", {
      track_id: tr.id,
      source_track_id: v.id,
      file_url: v.file_url,
      start_sec: start,
    }));
    await load();
  };

  const saveClip = async (c: ClipRow) => {
    await from("mix_clips").upsert({
      id: c.id,
      track_id: c.track_id,
      source_track_id: c.source_track_id,
      file_url: c.file_url,
      start_sec: c.start_sec,
      offset_sec: c.offset_sec,
      fade_in: c.fade_in,
      fade_out: c.fade_out,
    });
    setEditingClip(null);
    await load();
  };

  const deleteClip = async (clipId: string) => {
    await from("mix_clips").delete().eq("id", clipId);
    await load();
  };

  const decodeSource = async (fileUrl: string, trackId: string): Promise<WavData> => {
    const cached = wavCacheRef.current.get(trackId);
    if (cached) return cached;
    const url = await trackSignedUrl(fileUrl);
    const res = await fetch(url);
    const buf = await res.arrayBuffer();
    if (!audioCtxRef.current) {
      audioCtxRef.current = new AudioContext({ sampleRate: SR });
    }
    const audio = await audioCtxRef.current.decodeAudioData(buf);
    const n = Math.min(2, audio.numberOfChannels);
    const channels: Float32Array[] = [];
    for (let c = 0; c < n; c++) channels.push(audio.getChannelData(c));
    const wav: WavData = { sampleRate: audio.sampleRate, channels };
    wavCacheRef.current.set(trackId, wav);
    return wav;
  };

  const render = async (): Promise<Uint8Array> => {
    if (!project) throw new Error("Projet introuvable.");
    const inputs: MixTrackInput[] = [];
    for (const tr of project.tracks) {
      const clips: MixClipInput[] = [];
      for (const c of tr.clips) {
        if (!c.source_track_id || !c.file_url) continue;
        const src = await decodeSource(c.file_url, c.source_track_id);
        clips.push({
          source: src,
          startSec: c.start_sec,
          offsetSec: c.offset_sec,
          fadeIn: c.fade_in,
          fadeOut: c.fade_out,
        });
      }
      const volAuto = tr.auto.filter((a) => a.param !== "pan").map((a) => ({ tSec: a.t_sec, value: a.value }));
      const panAuto = tr.auto.filter((a) => a.param === "pan").map((a) => ({ tSec: a.t_sec, value: a.value }));
      inputs.push({
        label: tr.label,
        clips,
        muted: tr.muted,
        solo: tr.solo,
        volume: tr.volume,
        pan: tr.pan,
        volumeAutomation: volAuto,
        panAutomation: panAuto,
        fx: tr.fx,
      });
    }
    return mixToWav(inputs, SR);
  };

  const preview = async () => {
    setRendering(true);
    setError(null);
    try {
      const wav = await render();
      const blob = new Blob([wav.buffer as ArrayBuffer], { type: "audio/wav" });
      setPreviewUrl((old) => {
        if (old) URL.revokeObjectURL(old);
        return URL.createObjectURL(blob);
      });
    } catch (e) {
      setError(`${t("mix.errorDecode")} ${String(e)}`);
    } finally {
      setRendering(false);
    }
  };

  const download = async () => {
    setRendering(true);
    setError(null);
    try {
      const wav = await render();
      const blob = new Blob([wav.buffer as ArrayBuffer], { type: "audio/wav" });
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download = `mix-${(project?.name ?? "mix").replace(/[^\w-]+/g, "-")}.wav`;
      a.click();
      URL.revokeObjectURL(a.href);
    } catch (e) {
      setError(String(e));
    } finally {
      setRendering(false);
    }
  };

  const publish = async () => {
    if (!project || !sourceTrack) return;
    setBusy(true);
    setError(null);
    setInfo(null);
    try {
      const wav = await render();
      const blob = new Blob([wav.buffer as ArrayBuffer], { type: "audio/wav" });
      const err = await uploadTrack({
        file: blob,
        fileName: `mix-${project.name.replace(/[^\w-]+/g, "-")}.wav`,
        contentType: "audio/wav",
        title: sourceTrack.title,
        recordingDate: new Date().toISOString().substring(0, 10),
        status: "in_progress",
        versionLabel: `Mix — ${project.name}`,
        duration: wav.length > 44 ? (wav.length - 44) / (SR * 2 * 2) : null,
      });
      if (err) throw new Error(err);
      setInfo(t("mix.published"));
    } catch (e) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  const selectedTrack = project?.tracks.find((x) => x.id === selectedTrackId) ?? null;

  const updateSelected = (fn: (tr: TrackRow) => TrackRow) => {
    if (!project || !selectedTrack) return;
    const updated = fn(selectedTrack);
    setProject({ ...project, tracks: project.tracks.map((x) => (x.id === updated.id ? updated : x)) });
  };

  return (
    <main className="max-w-5xl mx-auto p-4 sm:p-6 space-y-4">
      <div className="flex items-center gap-3 flex-wrap">
        {sourceTrack && (
          <GLink href={`/tracks/${sourceTrack.id}`} className="text-blue-600 text-sm">
            {t("mix.back")}
          </GLink>
        )}
        <h1 className="text-2xl font-bold">🎚 {project?.name ?? t("mix.title")}</h1>
        <span className="text-sm text-zinc-500">{t("mix.title")}</span>
      </div>

      {error && <p className="text-red-600 text-sm">{error}</p>}
      {info && <p className="text-green-700 text-sm">{info}</p>}

      {!project ? (
        <p className="text-zinc-500">{t("common.loading")}</p>
      ) : (
        <>
          {/* Timeline des pistes */}
          <div className="border rounded-lg overflow-x-auto dark:border-zinc-800">
            <div style={{ width: Math.max(600, totalSec * PX_PER_SEC + 160) }}>
              {project.tracks.length === 0 && (
                <p className="p-4 text-sm text-zinc-500">{t("mix.empty")}</p>
              )}
              {project.tracks.map((tr) => (
                <div key={tr.id} className="flex border-b last:border-b-0 dark:border-zinc-800">
                  {/* Colonne label + contrôles */}
                  <div
                    className={`w-40 shrink-0 p-2 border-r dark:border-zinc-800 cursor-pointer ${
                      selectedTrackId === tr.id ? "bg-indigo-50 dark:bg-indigo-950" : ""
                    }`}
                    onClick={() => setSelectedTrackId(tr.id)}
                  >
                    <div className="flex items-center gap-1">
                      <span className="font-medium text-sm truncate">{tr.label}</span>
                    </div>
                    <div className="flex gap-1 mt-1">
                      <button
                        title="Mute"
                        onClick={(e) => {
                          e.stopPropagation();
                          const u = { ...tr, muted: !tr.muted };
                          setProject({
                            ...project,
                            tracks: project.tracks.map((x) => (x.id === tr.id ? u : x)),
                          });
                          void saveTrack(u);
                        }}
                        className={`text-xs px-1.5 py-0.5 rounded border ${
                          tr.muted
                            ? "bg-zinc-700 text-white border-zinc-700"
                            : "dark:border-zinc-700"
                        }`}
                      >
                        M
                      </button>
                      <button
                        title="Solo"
                        onClick={(e) => {
                          e.stopPropagation();
                          const u = { ...tr, solo: !tr.solo };
                          setProject({
                            ...project,
                            tracks: project.tracks.map((x) => (x.id === tr.id ? u : x)),
                          });
                          void saveTrack(u);
                        }}
                        className={`text-xs px-1.5 py-0.5 rounded border ${
                          tr.solo
                            ? "bg-amber-400 text-black border-amber-400"
                            : "dark:border-zinc-700"
                        }`}
                      >
                        S
                      </button>
                    </div>
                  </div>
                  {/* Timeline */}
                  <div className="relative flex-1 h-16 bg-zinc-50 dark:bg-zinc-900">
                    {tr.clips.map((c) => (
                      <div
                        key={c.id}
                        className={`absolute top-2 h-12 rounded border px-1 text-xs flex items-center cursor-grab ${
                          editingClip?.id === c.id
                            ? "bg-blue-200 border-blue-500 dark:bg-blue-900"
                            : "bg-indigo-100 border-indigo-300 dark:bg-indigo-950 dark:border-indigo-700"
                        }`}
                        style={{
                          left: c.start_sec * PX_PER_SEC,
                          width: Math.max(24, clipDurOf(c) * PX_PER_SEC),
                        }}
                        onPointerDown={(e) => {
                          const startX = e.clientX;
                          const startSec = c.start_sec;
                          const move = (ev: PointerEvent) => {
                            const d = (ev.clientX - startX) / PX_PER_SEC;
                            setProject({
                              ...project,
                              tracks: project.tracks.map((x) =>
                                x.id === tr.id
                                  ? { ...x, clips: x.clips.map((cc) => (cc.id === c.id ? { ...cc, start_sec: Math.max(0, startSec + d) } : cc)) }
                                  : x
                              ),
                            });
                          };
                          const up = (ev: PointerEvent) => {
                            window.removeEventListener("pointermove", move);
                            window.removeEventListener("pointerup", up);
                            const d = (ev.clientX - startX) / PX_PER_SEC;
                            void from("mix_clips")
                              .upsert({ ...c, start_sec: Math.max(0, startSec + d) });
                            void load();
                          };
                          window.addEventListener("pointermove", move);
                          window.addEventListener("pointerup", up);
                        }}
                        onClick={() => setEditingClip(c)}
                        title={`${c.start_sec.toFixed(1)}s`}
                      >
                        <span className="truncate">{c.start_sec.toFixed(1)}s</span>
                      </div>
                    ))}
                  </div>
                </div>
              ))}
            </div>
          </div>

          <div className="flex gap-2 flex-wrap">
            <button
              onClick={addTrack}
              className="rounded border px-3 py-1.5 text-sm hover:bg-zinc-100 dark:border-zinc-700 dark:hover:bg-zinc-800"
            >
              {t("mix.addTrack")}
            </button>
            <button
              onClick={preview}
              disabled={rendering}
              className="rounded bg-blue-600 px-3 py-1.5 text-sm text-white disabled:opacity-50"
            >
              {rendering ? t("mix.rendering") : t("mix.preview")}
            </button>
            <button
              onClick={download}
              disabled={rendering}
              className="rounded border px-3 py-1.5 text-sm hover:bg-zinc-100 dark:border-zinc-700 dark:hover:bg-zinc-800 disabled:opacity-50"
            >
              {t("mix.download")}
            </button>
            <button
              onClick={publish}
              disabled={busy || rendering}
              className="rounded bg-green-600 px-3 py-1.5 text-sm text-white disabled:opacity-50"
            >
              {busy ? t("mix.publishing") : t("mix.publish")}
            </button>
            <button
              onClick={deleteProject}
              className="rounded border border-red-300 px-3 py-1.5 text-sm text-red-600 hover:bg-red-50 dark:border-red-900 dark:hover:bg-red-950"
            >
              {t("mix.deleteProject")}
            </button>
          </div>

          {previewUrl && (
            <audio controls src={previewUrl} className="w-full" />
          )}

          {/* Panneau de la piste sélectionnée */}
          {selectedTrack && (
            <div className="border rounded-lg p-4 space-y-4 dark:border-zinc-800">
              <div className="flex gap-4 flex-wrap">
                <label className="text-sm flex flex-col gap-1">
                  {t("mix.volume")}
                  <input
                    type="range"
                    min={0}
                    max={1}
                    step={0.01}
                    value={selectedTrack.volume}
                    onChange={(e) =>
                      updateSelected((tr) => ({ ...tr, volume: Number(e.target.value) }))
                    }
                    onPointerUp={() => saveTrack({ ...selectedTrack, volume: selectedTrack.volume })}
                    onBlur={() => saveTrack({ ...selectedTrack, volume: selectedTrack.volume })}
                  />
                </label>
                <label className="text-sm flex flex-col gap-1">
                  {t("mix.pan")}
                  <input
                    type="range"
                    min={-1}
                    max={1}
                    step={0.01}
                    value={selectedTrack.pan}
                    onChange={(e) => updateSelected((tr) => ({ ...tr, pan: Number(e.target.value) }))}
                    onPointerUp={() => saveTrack({ ...selectedTrack, pan: selectedTrack.pan })}
                    onBlur={() => saveTrack({ ...selectedTrack, pan: selectedTrack.pan })}
                  />
                </label>
                <button
                  onClick={() => addClip(selectedTrack)}
                  className="rounded border px-3 py-1.5 text-sm hover:bg-zinc-100 dark:border-zinc-700 dark:hover:bg-zinc-800"
                >
                  {t("mix.addClip")}
                </button>
                <button
                  onClick={() => deleteTrack(selectedTrack.id)}
                  className="rounded border border-red-300 px-3 py-1.5 text-sm text-red-600 hover:bg-red-50 dark:border-red-900 dark:hover:bg-red-950"
                >
                  {t("mix.deleteTrack")}
                </button>
              </div>

              {/* EQ 3 bandes + passe-haut (M2) */}
              <div className="space-y-1">
                <div className="flex items-center gap-3">
                  <span className="text-sm font-semibold">{t("mix.eq")}</span>
                  <label className="text-sm flex items-center gap-1">
                    <input
                      type="checkbox"
                      checked={selectedTrack.fx.highPassHz > 0}
                      onChange={(e) => {
                        const fx: TrackFx = { ...selectedTrack.fx, highPassHz: e.target.checked ? 200 : 0 };
                        updateSelected((tr) => ({ ...tr, fx }));
                        void saveFx(selectedTrack.id, fx);
                      }}
                    />
                    {t("mix.highpass")}
                  </label>
                </div>
                {(
                  [
                    ["low", "lowDb", t("mix.low")] as const,
                    ["mid", "midDb", t("mix.mid")] as const,
                    ["high", "highDb", t("mix.high")] as const,
                  ]
                ).map(([key, field, label]) => (
                  <div key={key} className="flex items-center gap-2">
                    <span className="w-16 text-xs">{label}</span>
                    <input
                      type="range"
                      min={-12}
                      max={12}
                      step={1}
                      value={selectedTrack.fx[field]}
                      onChange={(e) => {
                        const fx: TrackFx = { ...selectedTrack.fx, [field]: Number(e.target.value) };
                        updateSelected((tr) => ({ ...tr, fx }));
                      }}
                      onPointerUp={() => saveFx(selectedTrack.id, selectedTrack.fx)}
                      onBlur={() => saveFx(selectedTrack.id, selectedTrack.fx)}
                      className="flex-1"
                    />
                    <span className="w-12 text-xs text-right">{Math.round(selectedTrack.fx[field])} dB</span>
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* Édition du clip sélectionné */}
          {editingClip && (
            <div className="border rounded-lg p-4 space-y-2 dark:border-zinc-800">
              <p className="text-sm font-medium">Clip @ {editingClip.start_sec.toFixed(1)}s</p>
              <div className="flex gap-3 flex-wrap">
                {(
                  [
                    ["startSec", "start_sec", t("mix.startSec")] as const,
                    ["offsetSec", "offset_sec", t("mix.offsetSec")] as const,
                    ["fadeIn", "fade_in", t("mix.fadeIn")] as const,
                    ["fadeOut", "fade_out", t("mix.fadeOut")] as const,
                  ]
                ).map(([key, field, label]) => (
                  <label key={key} className="text-xs flex flex-col gap-1">
                    {label}
                    <input
                      type="number"
                      step="0.1"
                      min="0"
                      defaultValue={editingClip[field]}
                      className="border rounded px-2 py-1 w-24 dark:bg-zinc-900 dark:border-zinc-700"
                      onBlur={(e) => {
                        const v = Math.max(0, Number(e.target.value) || 0);
                        setEditingClip({ ...editingClip, [field]: v });
                      }}
                    />
                  </label>
                ))}
              </div>
              <div className="flex gap-2">
                <button
                  onClick={() => editingClip && saveClip(editingClip)}
                  className="rounded bg-blue-600 px-3 py-1.5 text-sm text-white"
                >
                  {t("mix.save")}
                </button>
                <button
                  onClick={() => deleteClip(editingClip.id)}
                  className="rounded border border-red-300 px-3 py-1.5 text-sm text-red-600 dark:border-red-900"
                >
                  {t("common.delete")}
                </button>
                <button
                  onClick={() => setEditingClip(null)}
                  className="rounded border px-3 py-1.5 text-sm dark:border-zinc-700"
                >
                  {t("common.cancel")}
                </button>
              </div>
            </div>
          )}
        </>
      )}
    </main>
  );
}
