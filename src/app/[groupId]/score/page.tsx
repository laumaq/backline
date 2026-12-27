// src/app/[groupId]/score/page.tsx — éditeur/lecteur de partitions écrites
// (piano-roll). ?id=<scoreId> pour charger, ?track=<trackId> pour lier à un
// morceau. Sauvegarde dans la table scores (data JSON, scopé groupe via from()).

"use client";

import { from, groupPayload } from "@/lib/group";
import { Suspense, useCallback, useEffect, useRef, useState } from "react";
import { useSearchParams } from "next/navigation";
import GLink from "@/components/GLink";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import {
  INSTRUMENTS,
  emptyScore,
  midiToFreq,
  renderScore,
  type Instrument,
  type ScoreData,
  type ScoreLane,
  type ScoreNote,
} from "@/lib/score";

const PITCH_MIN = 36; // do2
const PITCH_MAX = 84; // do6
const BEATS = 64; // 16 mesures 4/4
const CELL_W = 26;
const CELL_H = 16;

export default function ScorePage() {
  return (
    <Suspense fallback={<main className="w-full max-w-5xl mx-auto p-4 sm:p-8" />}>
      <ScoreInner />
    </Suspense>
  );
}

function ScoreInner() {
  const { t } = useI18n();
  const { gpath: gp } = useGroup();
  const searchParams = useSearchParams();
  const scoreId = searchParams.get("id");
  const trackId = searchParams.get("track");

  const [id, setId] = useState<string | null>(scoreId);
  const [title, setTitle] = useState("");
  const [score, setScore] = useState<ScoreData>(emptyScore());
  const [lane, setLane] = useState(0);
  const [dur, setDur] = useState(1);
  const [playing, setPlaying] = useState(false);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(!!scoreId);

  const canvasRef = useRef<HTMLCanvasElement>(null);
  const audioRef = useRef<{ ctx: AudioContext; src: AudioBufferSourceNode } | null>(null);

  // Chargement d'une partition existante.
  useEffect(() => {
    if (!scoreId) return;
    from("scores")
      .select("id, title, data, track_id")
      .eq("id", scoreId)
      .maybeSingle()
      .then(({ data, error: e }) => {
        if (e) setError(e.message);
        else if (data) {
          setId(data.id);
          setTitle(data.title);
          setScore((data.data as ScoreData) ?? emptyScore());
        }
        setLoading(false);
      });
  }, [scoreId]);

  const instrLabel = (i: Instrument) =>
    t(
      `score.instr${i[0].toUpperCase()}${i
        .slice(1)
        .replace(/_([a-z])/g, (_m, c: string) => c.toUpperCase())}`
    );

  // --- Piano-roll ---
  const draw = useCallback(() => {
    const cv = canvasRef.current;
    if (!cv) return;
    const ctx = cv.getContext("2d");
    if (!ctx) return;
    const sc = score;
    const ln = lane;
    const rows = PITCH_MAX - PITCH_MIN + 1;
    ctx.clearRect(0, 0, cv.width, cv.height);
    // fond + grille
    for (let b = 0; b <= BEATS; b++) {
      ctx.strokeStyle = b % 4 === 0 ? "#3b342c" : "#282320";
      ctx.beginPath();
      ctx.moveTo(b * CELL_W + 0.5, 0);
      ctx.lineTo(b * CELL_W + 0.5, cv.height);
      ctx.stroke();
    }
    for (let r = 0; r <= rows; r++) {
      const y = r * CELL_H;
      const pitch = PITCH_MAX - r;
      const isBlack = [1, 3, 6, 8, 10].includes(pitch % 12);
      ctx.fillStyle = isBlack ? "#1e1a16" : "#161310";
      ctx.fillRect(0, y, cv.width, CELL_H);
      ctx.strokeStyle = "#282320";
      ctx.beginPath();
      ctx.moveTo(0, y + 0.5);
      ctx.lineTo(cv.width, y + 0.5);
      ctx.stroke();
    }
    // notes
    sc.lanes.forEach((l, li) => {
      const active = li === ln;
      ctx.fillStyle = active ? "#FFB224" : "#8a6a10";
      for (const n of l.notes) {
        const x = n.s * CELL_W;
        const y = (PITCH_MAX - n.p) * CELL_H;
        ctx.globalAlpha = active ? 0.95 : 0.45;
        ctx.fillRect(x + 1, y + 1, Math.max(2, n.d * CELL_W - 2), CELL_H - 2);
      }
      ctx.globalAlpha = 1;
    });
    // libellés de mesures
    ctx.fillStyle = "#8a8177";
    ctx.font = "10px sans-serif";
    for (let m = 0; m < BEATS / 4; m++) {
      ctx.fillText(String(m + 1), m * 4 * CELL_W + 3, 10);
    }
  }, [score, lane]);

  useEffect(() => {
    draw();
  }, [draw]);

  const cellAt = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const rect = (e.target as HTMLCanvasElement).getBoundingClientRect();
    const x = (e.clientX - rect.left) / (rect.width / (BEATS * CELL_W));
    const y = (e.clientY - rect.top) / (rect.height / ((PITCH_MAX - PITCH_MIN + 1) * CELL_H));
    const beat = Math.max(0, Math.min(BEATS - 1, Math.floor(x / CELL_W)));
    const pitch = PITCH_MAX - Math.max(0, Math.min(PITCH_MAX - PITCH_MIN, Math.floor(y / CELL_H)));
    return { beat, pitch };
  };

  const toggleNote = (beat: number, pitch: number, add: boolean) => {
    setScore((sc) => {
      const lanes = sc.lanes.map((l) => ({ ...l, notes: [...l.notes] }));
      const cur = lanes[lane];
      if (!cur) return sc;
      const i = cur.notes.findIndex((n) => n.p === pitch && n.s === beat);
      if (i >= 0) {
        if (!add) cur.notes.splice(i, 1);
      } else if (add) {
        cur.notes.push({ p: pitch, s: beat, d: dur, v: 0.9 });
        cur.notes.sort((a, b) => a.s - b.s || a.p - b.p);
      }
      return { ...sc, lanes };
    });
    setSaved(false);
  };

  const onPointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const { beat, pitch } = cellAt(e);
    const cur = score.lanes[lane];
    const exists = cur?.notes.some((n) => n.p === pitch && n.s === beat) ?? false;
    (e.target as HTMLCanvasElement).setPointerCapture(e.pointerId);
    toggleNote(beat, pitch, !exists);
  };
  const onPointerMove = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (!e.buttons) return;
    const { beat, pitch } = cellAt(e);
    const cur = score.lanes[lane];
    const exists = cur?.notes.some((n) => n.p === pitch && n.s === beat) ?? false;
    if (!exists) toggleNote(beat, pitch, true);
  };

  // --- Lecture ---
  const stop = useCallback(() => {
    audioRef.current?.src.stop();
    audioRef.current?.ctx.close();
    audioRef.current = null;
    setPlaying(false);
  }, []);

  const play = () => {
    stop();
    const pcm = renderScore(score);
    const ctx = new AudioContext();
    const buf = ctx.createBuffer(1, pcm.length, 44100);
    buf.copyToChannel(pcm as unknown as Float32Array<ArrayBuffer>, 0);
    const src = ctx.createBufferSource();
    src.buffer = buf;
    src.connect(ctx.destination);
    src.onended = () => setPlaying(false);
    src.start();
    audioRef.current = { ctx, src };
    setPlaying(true);
  };

  // --- Sauvegarde ---
  const save = async () => {
    setError(null);
    const row = groupPayload("scores", {
      ...(id ? { id } : {}),
      track_id: trackId || null,
      title: title.trim() || "Sans titre",
      data: score,
      updated_at: new Date().toISOString(),
    });
    const { data, error: e } = await from("scores")
      .upsert(row)
      .select("id")
      .single();
    if (e) setError(e.message);
    else {
      if (data) setId(data.id as string);
      setSaved(true);
    }
  };

  const addLane = () => {
    setScore((sc) => {
      const lanes: ScoreLane[] = [...sc.lanes, { instrument: "piano", notes: [] }];
      setLane(lanes.length - 1);
      return { ...sc, lanes };
    });
    setSaved(false);
  };

  const setInstrument = (i: Instrument) => {
    setScore((sc) => {
      const lanes = sc.lanes.map((l, li) => (li === lane ? { ...l, instrument: i } : l));
      return { ...sc, lanes };
    });
    setSaved(false);
  };

  const deleteLane = () => {
    setScore((sc) => ({ ...sc, lanes: sc.lanes.filter((_, li) => li !== lane) }));
    setLane((l) => Math.max(0, l - 1));
    setSaved(false);
  };

  const setTempo = (bpm: number) => {
    setScore((sc) => ({ ...sc, tempo: Math.max(30, Math.min(300, bpm || 120)) }));
    setSaved(false);
  };

  const inputCls = "rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700";
  const rows = PITCH_MAX - PITCH_MIN + 1;

  return (
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-4">
      <div className="flex items-center gap-3 flex-wrap">
        <h1 className="text-2xl font-bold">{t("score.title")}</h1>
        <GLink href="/partitions" className="text-sm text-blue-600 hover:underline">
          ← {t("partitions.title")}
        </GLink>
      </div>
      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">{t("common.loading")}</p>}

      {/* barre d'outils */}
      <div className="flex gap-2 items-center flex-wrap">
        <input
          value={title}
          onChange={(e) => { setTitle(e.target.value); setSaved(false); }}
          placeholder={t("score.titlePh")}
          className={`${inputCls} w-56`}
        />
        <label className="text-sm text-zinc-500 flex items-center gap-1">
          {t("score.tempo")}
          <input
            type="number" min={30} max={300} value={score.tempo}
            onChange={(e) => setTempo(Number(e.target.value))}
            className={`${inputCls} w-20`}
          />
        </label>
        <label className="text-sm text-zinc-500 flex items-center gap-1">
          {t("score.duration")}
          <select value={dur} onChange={(e) => setDur(Number(e.target.value))} className={inputCls}>
            {[0.5, 1, 2, 4].map((d) => (
              <option key={d} value={d}>{d} {t("score.beats")}</option>
            ))}
          </select>
        </label>
        {playing ? (
          <button onClick={stop} className="rounded bg-red-600 px-4 py-2 text-white">{t("score.stop")}</button>
        ) : (
          <button onClick={play} className="rounded bg-blue-600 px-4 py-2 text-white">{t("score.play")}</button>
        )}
        <button onClick={save} className="rounded border px-4 py-2 dark:border-zinc-700">
          {saved ? t("score.saved") : t("score.save")}
        </button>
      </div>

      {/* pistes */}
      <div className="flex gap-2 items-center flex-wrap">
        {score.lanes.map((l, li) => (
          <button
            key={li}
            onClick={() => setLane(li)}
            className={`rounded px-3 py-1.5 text-sm border ${
              li === lane
                ? "bg-blue-600/15 border-blue-600 text-[#FFB224] font-semibold"
                : "border-zinc-300 dark:border-zinc-700"
            }`}
          >
            {li + 1}. {instrLabel(l.instrument)}
          </button>
        ))}
        <button onClick={addLane} className="rounded border px-3 py-1.5 text-sm dark:border-zinc-700">
          {t("score.addLane")}
        </button>
        {score.lanes.length > 0 && (
          <>
            <select
              value={score.lanes[lane]?.instrument ?? "piano"}
              onChange={(e) => setInstrument(e.target.value as Instrument)}
              className={inputCls}
            >
              {INSTRUMENTS.map((i) => (
                <option key={i} value={i}>{instrLabel(i)}</option>
              ))}
            </select>
            <button onClick={deleteLane} className="text-xs text-red-500">
              {t("score.deleteLane")}
            </button>
          </>
        )}
      </div>

      {/* piano-roll */}
      <div className="overflow-auto rounded-lg border dark:border-zinc-800 max-h-[70vh]">
        <canvas
          ref={canvasRef}
          width={BEATS * CELL_W}
          height={rows * CELL_H}
          className="block touch-none cursor-crosshair"
          onPointerDown={onPointerDown}
          onPointerMove={onPointerMove}
        />
      </div>
      <p className="text-xs text-zinc-500">
        {midiToFreq(60).toFixed(1)} Hz — {t("score.duration")} : {dur}
      </p>
    </main>
  );
}
