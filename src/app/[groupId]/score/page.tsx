// src/app/[groupId]/score/page.tsx — éditeur/lecteur de partitions écrites :
// notation classique (portées, clé, armure, chiffrage, altérations), saisie
// directement sur la portée. ?id=<scoreId> pour charger, ?track=<trackId>
// pour lier à un morceau. Sauvegarde dans la table scores (scopé groupe).

"use client";

import { from, groupPayload } from "@/lib/group";
import { Suspense, useCallback, useEffect, useRef, useState } from "react";
import { useSearchParams } from "next/navigation";
import GLink from "@/components/GLink";
import ScoreEditor from "@/components/ScoreEditor";
import { scoreToMidi } from "@/lib/midi";
import { useI18n } from "@/lib/i18n";
import {
  INSTRUMENTS,
  emptyScore,
  renderScore,
  type Accidental,
  type Instrument,
  effectiveBeats,
  type ScoreData,
  type ScoreLane,
  type ScoreNote,
} from "@/lib/score";
import {
  beatsPerMeasure,
  pasteNoteAt,
  pitchToStep,
  removeNote,
  stepToPitch,
  updateNote,
  type Cursor,
} from "@/lib/scoreNotation";
import type { NoteSelection } from "@/components/ScoreEditor";

const DURATIONS = [
  { d: 4, glyph: "𝅝", label: "ronde" },
  { d: 2, glyph: "𝅗𝅥", label: "blanche" },
  { d: 1, glyph: "𝅘𝅥", label: "noire" },
  { d: 0.5, glyph: "𝅘𝅥𝅮", label: "croche" },
  { d: 0.25, glyph: "𝅘𝅥𝅯", label: "double" },
];
const TIME_SIGS: [number, number][] = [
  [4, 4],
  [3, 4],
  [2, 4],
  [6, 8],
  [3, 8],
];

export default function ScorePage() {
  return (
    <Suspense fallback={<main className="w-full max-w-5xl mx-auto p-4 sm:p-8" />}>
      <ScoreInner />
    </Suspense>
  );
}

function ScoreInner() {
  const { t } = useI18n();
  const searchParams = useSearchParams();
  const scoreId = searchParams.get("id");
  const trackId = searchParams.get("track");

  const [id, setId] = useState<string | null>(scoreId);
  const [title, setTitle] = useState("");
  const [score, setScore] = useState<ScoreData>(emptyScore());
  const [cursor, setCursor] = useState<Cursor>({ lane: 0, measure: 0, beat: 0 });
  const [width, setWidth] = useState(760);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  useEffect(() => {
    const onResize = () => setWidth(Math.max(320, Math.min(1200, window.innerWidth - 32)));
    onResize();
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  const [selected, setSelected] = useState<NoteSelection | null>(null);
  const [clip, setClip] = useState<ScoreNote | null>(null);
  const [rest, setRest] = useState(false);
  const [dot, setDot] = useState(false);
  const [erase, setErase] = useState(false);
  const [tie, setTie] = useState(false);
  const [slur, setSlur] = useState(false);
  const [tuplet, setTuplet] = useState<number | undefined>(undefined);
  const [dyn, setDyn] = useState<string | undefined>(undefined);
  const [zoom, setZoom] = useState(1);
  const [playhead, setPlayhead] = useState<number | null>(null);
  const [loopA, setLoopA] = useState<number | null>(null); // temps absolu (beats)
  const [loopB, setLoopB] = useState<number | null>(null);
  const [undoStack, setUndoStack] = useState<ScoreData[]>([]);
  const [redoStack, setRedoStack] = useState<ScoreData[]>([]);
  const lane = cursor.lane;
  const [dur, setDur] = useState(1);
  const [acc, setAcc] = useState<Accidental | null>(null);
  const [playing, setPlaying] = useState(false);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(!!scoreId);

  const audioRef = useRef<{ ctx: AudioContext; src: AudioBufferSourceNode } | null>(null);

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

  /** Applique un nouveau score en poussant l'ancien dans l'undo. */
  const commit = (next: ScoreData) => {
    setUndoStack((u) => [...u.slice(-49), score]);
    setRedoStack([]);
    setScore(next);
    setSaved(false);
  };
  const undo = () => {
    if (undoStack.length === 0) return;
    const prev = undoStack[undoStack.length - 1];
    setUndoStack(undoStack.slice(0, -1));
    setRedoStack([...redoStack, score]);
    setScore(prev);
    setSaved(false);
  };
  const redo = () => {
    if (redoStack.length === 0) return;
    const next = redoStack[redoStack.length - 1];
    setRedoStack(redoStack.slice(0, -1));
    setUndoStack([...undoStack, score]);
    setScore(next);
    setSaved(false);
  };

  const instrLabel = (i: Instrument) =>
    t(
      `score.instr${i[0].toUpperCase()}${i
        .slice(1)
        .replace(/_([a-z])/g, (_m, c: string) => c.toUpperCase())}`
    );

  const stop = useCallback(() => {
    audioRef.current?.src.stop();
    audioRef.current?.ctx.close();
    audioRef.current = null;
    setPlaying(false);
    setPlayhead(null);
    if (rafRef.current) cancelAnimationFrame(rafRef.current);
  }, []);

  const rafRef = useRef<number | null>(null);
  const totalBeats = (() => {
    const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
    let max = bpm;
    for (const l of score.lanes) for (const n of l.notes) max = Math.max(max, n.s + effectiveBeats(n));
    return max;
  })();

  const play = () => {
    stop();
    // boucle A-B : on ne rend que la portion [A, B] et on boucle dessus
    const a = loopA ?? 0;
    const b = loopB ?? totalBeats;
    const fromBeat = Math.min(a, b);
    const toBeat = Math.max(a, b);
    const full = renderScore(score);
    const beatSec = 60 / score.tempo;
    const pcm = (loopA != null && loopB != null)
      ? full.slice(Math.floor(fromBeat * beatSec * 44100), Math.ceil(toBeat * beatSec * 44100))
      : full;
    const ctx = new AudioContext();
    const buf = ctx.createBuffer(1, pcm.length, 44100);
    buf.copyToChannel(pcm as unknown as Float32Array<ArrayBuffer>, 0);
    const src = ctx.createBufferSource();
    src.buffer = buf;
    src.loop = loopA != null && loopB != null;
    src.connect(ctx.destination);
    const t0 = ctx.currentTime;
    src.onended = () => {
      if (src.loop) return; // boucle infinie : ne se termine que via stop()
      setPlaying(false);
      setPlayhead(null);
      if (rafRef.current) cancelAnimationFrame(rafRef.current);
    };
    src.start(0, loopA != null && loopB != null ? fromBeat * beatSec * 44100 / 44100 * 0 : 0);
    audioRef.current = { ctx, src };
    setPlaying(true);
    const tick = () => {
      let pos = (ctx.currentTime - t0) / beatSec + fromBeat;
      if (src.loop && toBeat > fromBeat) pos = fromBeat + (pos - fromBeat) % (toBeat - fromBeat);
      setPlayhead(pos);
      rafRef.current = requestAnimationFrame(tick);
    };
    tick();
  };

  const exportMidi = () => {
    const bytes = scoreToMidi(score);
    const blob = new Blob([bytes as unknown as BlobPart], { type: "audio/midi" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `${title || "partition"}.mid`;
    a.click();
    URL.revokeObjectURL(a.href);
  };

  const exportPng = () => {
    const cv = canvasRef.current;
    if (!cv) return;
    const a = document.createElement("a");
    a.href = cv.toDataURL("image/png");
    a.download = `${title || "partition"}.png`;
    a.click();
  };

  const printScore = () => window.print();

  const save = async () => {
    setError(null);
    const row = groupPayload("scores", {
      ...(id ? { id } : {}),
      track_id: trackId || null,
      title: title.trim() || "Sans titre",
      data: score,
      updated_at: new Date().toISOString(),
    });
    const { data, error: e } = await from("scores").upsert(row).select("id").single();
    if (e) setError(e.message);
    else {
      if (data) setId(data.id as string);
      setSaved(true);
    }
  };

  // raccourcis clavier
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const tag = (e.target as HTMLElement)?.tagName;
      if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return;
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") {
        e.preventDefault();
        if (e.shiftKey) redo(); else undo();
        return;
      }
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "y") {
        e.preventDefault();
        redo();
        return;
      }
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "s") {
        e.preventDefault();
        save();
        return;
      }
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "c" && selected) {
        e.preventDefault();
        const n = score.lanes[selected.lane]?.notes.find(
          (x) => Math.abs(x.s - selected.s) < 1e-6 && x.p === selected.p
        );
        if (n) setClip(n);
        return;
      }
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "v" && clip) {
        e.preventDefault();
        const r = pasteNoteAt(score, cursor, clip);
        commit(r.score);
        setCursor(r.cursor);
        setSelected(null);
        return;
      }
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "d" && selected) {
        e.preventDefault();
        const n = score.lanes[selected.lane]?.notes.find(
          (x) => Math.abs(x.s - selected.s) < 1e-6 && x.p === selected.p
        );
        if (n) {
          const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
          const sAbs = selected.s + effectiveBeats(n);
          const r = pasteNoteAt(score, { lane: selected.lane, measure: Math.floor(sAbs / bpm), beat: sAbs % bpm }, n);
          commit(r.score);
        }
        return;
      }
      if (e.key === "Tab") {
        // trou : avance le curseur d'une durée sans rien écrire
        e.preventDefault();
        setCursor((c) => {
          const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
          let beat = c.beat + dur * (dot ? 1.5 : 1);
          let measure = c.measure;
          while (beat >= bpm) { beat -= bpm; measure += 1; }
          return { ...c, measure, beat };
        });
        return;
      }
      if (e.key === " ") {
        e.preventDefault();
        if (playing) stop(); else play();
      } else if (e.key >= "1" && e.key <= "5") {
        setDur([4, 2, 1, 0.5, 0.25][Number(e.key) - 1]);
      } else if (e.key === "#") setAcc(acc === "sharp" ? null : "sharp");
      else if (e.key === "b") setAcc(acc === "flat" ? null : "flat");
      else if (e.key === "n") setAcc(acc === "natural" ? null : "natural");
      else if (e.key === "r") setRest((v) => !v);
      else if (e.key === ".") setDot((v) => !v);
      else if (e.key === "e") setErase((v) => !v);
      else if (e.key === "l") {
        const v = !tie;
        if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { tie: v }));
        else setTie(v);
      } else if (e.key === "s") {
        const v = !slur;
        if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { slur: v }));
        else setSlur(v);
      } else if (e.key === "t") {
        const cycle = [undefined, 3, 5, 6, 7];
        const v = cycle[(cycle.indexOf(tuplet) + 1) % cycle.length];
        if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { tuplet: v ?? null }));
        else setTuplet(v);
      } else if (e.key === "d") {
        const cycle = [undefined, "ppp", "pp", "p", "mp", "mf", "f", "ff", "fff"];
        const v = cycle[(cycle.indexOf(dyn) + 1) % cycle.length];
        if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { dyn: v ?? null }));
        else setDyn(v);
      }
      else if (e.key === "Backspace" || e.key === "Delete") {
        if (selected) {
          commit(removeNote(score, selected.lane, selected.s, selected.p));
          setSelected(null);
        }
      } else if (e.key === "ArrowUp" || e.key === "ArrowDown" || e.key === "ArrowLeft" || e.key === "ArrowRight") {
        e.preventDefault();
        if (selected) {
          const keySig = score.keySig ?? 0;
          if (e.key === "ArrowUp" || e.key === "ArrowDown") {
            // monte / descend d'un degré diatonique
            const step = pitchToStep(selected.p, keySig) + (e.key === "ArrowUp" ? 1 : -1);
            const np = stepToPitch(step, keySig);
            commit(updateNote(score, selected.lane, selected.s, selected.p, { p: np }));
            setSelected({ ...selected, p: np });
          } else {
            // gauche = plus court, droite = plus long (par paliers de durées)
            const note = score.lanes[selected.lane]?.notes.find(
              (n) => Math.abs(n.s - selected.s) < 1e-6 && n.p === selected.p
            );
            const cur = note?.d ?? dur;
            const idx = DURATIONS.findIndex((x) => x.d === cur);
            const next = Math.max(0, Math.min(DURATIONS.length - 1, idx + (e.key === "ArrowRight" ? -1 : 1)));
            commit(updateNote(score, selected.lane, selected.s, selected.p, { d: DURATIONS[next].d }));
          }
        } else {
          const d = e.key === "ArrowRight" ? 0.25 : -0.25;
          setCursor((c) => {
            const bpm = 4 / (score.timeSig?.[1] ?? 4) * (score.timeSig?.[0] ?? 4);
            let beat = c.beat + d;
            let measure = c.measure;
            while (beat < 0) { beat += bpm; measure -= 1; }
            while (beat >= bpm) { beat -= bpm; measure += 1; }
            return { ...c, measure: Math.max(0, measure), beat };
          });
        }
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  });


  const addLane = () => {
    setScore((sc) => {
      const lanes: ScoreLane[] = [...sc.lanes, { instrument: "piano", notes: [] }];
      setCursor((c) => ({ ...c, lane: lanes.length - 1, measure: 0, beat: 0 }));
      setCursor({ lane: lanes.length - 1, measure: 0, beat: 0 });
      return { ...sc, lanes };
    });
    setSaved(false);
  };

  const setInstrument = (i: Instrument) => {
    setScore((sc) => ({
      ...sc,
      lanes: sc.lanes.map((l, li) => (li === lane ? { ...l, instrument: i } : l)),
    }));
    setSaved(false);
  };

  const deleteLane = () => {
    setScore((sc) => ({ ...sc, lanes: sc.lanes.filter((_, li) => li !== lane) }));
    setCursor((c) => ({ ...c, lane: Math.max(0, c.lane - 1) }));
    setCursor((c) => ({ ...c, lane: Math.max(0, lane - 1) }));
    setSaved(false);
  };

  const setTempo = (bpm: number) => {
    setScore((sc) => ({ ...sc, tempo: Math.max(30, Math.min(300, bpm || 120)) }));
    setSaved(false);
  };
  const setClef = (clef: "treble" | "bass") => {
    setScore((sc) => ({ ...sc, clef }));
    setSaved(false);
  };
  const setKeySig = (k: number) => {
    setScore((sc) => ({ ...sc, keySig: k }));
    setSaved(false);
  };
  const setTimeSig = (ts: [number, number]) => {
    setScore((sc) => ({ ...sc, timeSig: ts }));
    setSaved(false);
  };

  const inputCls = "rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700";
  const toolBtn = (active: boolean) =>
    `rounded border px-2 py-1 text-sm ${active ? "bg-blue-600/15 border-blue-600 text-[#FFB224] font-semibold" : "dark:border-zinc-700"}`;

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
          className={`${inputCls} w-48`}
        />
        <label className="text-sm text-zinc-500 flex items-center gap-1">
          {t("score.tempo")}
          <input
            type="number" min={30} max={300} value={score.tempo}
            onChange={(e) => setTempo(Number(e.target.value))}
            className={`${inputCls} w-20`}
          />
        </label>
        <span className="text-sm text-zinc-500">{t("score.duration")}</span>
        {DURATIONS.map((d) => (
          <button
            key={d.d}
            onClick={() => {
              if (selected) {
                commit(updateNote(score, selected.lane, selected.s, selected.p, { d: d.d }));
              } else setDur(d.d);
            }}
            className={toolBtn(dur === d.d)}
            title={d.label + " [" + ["1","2","3","4","5"][DURATIONS.indexOf(d)] + "]"}
          >
            {d.glyph}
          </button>
        ))}
        {selected && (
          <input
            value={
              score.lanes[selected.lane]?.notes.find(
                (n) => Math.abs(n.s - selected.s) < 1e-6 && n.p === selected.p
              )?.lyric ?? ""
            }
            onChange={(e) =>
              commit(updateNote(score, selected.lane, selected.s, selected.p, { lyric: e.target.value || null }))
            }
            placeholder={t("score.lyricPh")}
            className={`${inputCls} w-32`}
            title={t("score.lyric")}
          />
        )}
        {selected && (
          <button
            onClick={() => {
              commit(removeNote(score, selected.lane, selected.s, selected.p));
              setSelected(null);
            }}
            className="rounded border border-red-500 px-2 py-1 text-sm text-red-500"
            title={t("score.deleteNote") + " [Backspace]"}
          >
            🗑 {t("score.deleteNote")}
          </button>
        )}
        <span className="text-sm text-zinc-500 ml-2">♯♭</span>
        {(["sharp", "flat", "natural"] as Accidental[]).map((a) => (
          <button
            key={a}
            onClick={() => {
              const v = acc === a ? null : a;
              if (selected) {
                commit(updateNote(score, selected.lane, selected.s, selected.p, { acc: v }));
              } else setAcc(v);
            }}
            className={toolBtn(acc === a)}
            title={a === "sharp" ? "♯ [touche #]" : a === "flat" ? "♭ [touche b]" : "♮ [touche n]"}
          >
            {a === "sharp" ? "♯" : a === "flat" ? "♭" : "♮"}
          </button>
        ))}
        <button onClick={() => setAcc(null)} className={toolBtn(acc === null)} title={t("score.accNone")}>
          {t("score.accNone")}
        </button>
        <select
          value={score.clef ?? "treble"}
          onChange={(e) => setClef(e.target.value as "treble" | "bass")}
          className={inputCls}
          title={t("score.clef")}
        >
          <option value="treble">{t("score.clefTreble")}</option>
          <option value="bass">{t("score.clefBass")}</option>
        </select>
        <select
          value={score.keySig ?? 0}
          onChange={(e) => setKeySig(Number(e.target.value))}
          className={inputCls}
          title={t("score.keySig")}
        >
          {Array.from({ length: 15 }, (_, i) => i - 7).map((k) => (
            <option key={k} value={k}>
              {k > 0 ? `${k}♯` : k < 0 ? `${-k}♭` : t("score.keyNone")}
            </option>
          ))}
        </select>
        <select
          value={`${score.timeSig ?? [4, 4]}`}
          onChange={(e) => {
            const [a, b] = e.target.value.split(",").map(Number) as [number, number];
            setTimeSig([a, b]);
          }}
          className={inputCls}
          title={t("score.timeSig")}
        >
          {TIME_SIGS.map(([a, b]) => (
            <option key={`${a}/${b}`} value={`${a},${b}`}>{a}/{b}</option>
          ))}
        </select>
        <span className="text-sm text-zinc-500 ml-2">⊞</span>
        <select
          value={score.perRow ?? 0}
          onChange={(e) => commit({ ...score, perRow: Number(e.target.value) })}
          className={inputCls}
          title={t("score.perRow")}
        >
          <option value={0}>{t("score.perRowAuto")}</option>
          {[2, 3, 4, 6, 8].map((n) => (
            <option key={n} value={n}>{n}/⏷</option>
          ))}
        </select>
        <span className="text-sm text-zinc-500 ml-2">🔁</span>
        <button
          onClick={() => {
            const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
            setLoopA(cursor.measure * bpm + cursor.beat);
          }}
          className={toolBtn(loopA != null)}
          title={t("score.loopA")}
        >
          A
        </button>
        <button
          onClick={() => {
            const bpm = beatsPerMeasure(score.timeSig ?? [4, 4]);
            setLoopB(cursor.measure * bpm + cursor.beat);
          }}
          className={toolBtn(loopB != null)}
          title={t("score.loopB")}
        >
          B
        </button>
        {(loopA != null || loopB != null) && (
          <button
            onClick={() => { setLoopA(null); setLoopB(null); }}
            className={toolBtn(false)}
            title={t("score.loopClear")}
          >
            ✕
          </button>
        )}
        <span className="text-sm text-zinc-500 ml-2">⬇</span>
        <button onClick={exportMidi} className={toolBtn(false)} title="MIDI (.mid)">🎵</button>
        <button onClick={exportPng} className={toolBtn(false)} title="PNG">🖼</button>
        <button onClick={printScore} className={toolBtn(false)} title={t("score.print")}>🖨</button>
        {playing ? (
          <button onClick={stop} className="rounded bg-red-600 px-4 py-2 text-white" title={t("score.stop") + " [Espace]"}>{t("score.stop")}</button>
        ) : (
          <button onClick={play} className="rounded bg-blue-600 px-4 py-2 text-white" title={t("score.play") + " [Espace]"}>{t("score.play")}</button>
        )}
        <button
          onClick={() => { setRest((v) => !v); }}
          className={toolBtn(rest)}
          title={t("score.rest") + " [r]"}
        >
          𝄽
        </button>
        <button
          onClick={() => setDot((v) => !v)}
          className={toolBtn(dot)}
          title={t("score.dot") + " [.]"}
        >
          ·
        </button>
        <button
          onClick={() => setErase((v) => !v)}
          className={toolBtn(erase)}
          title={t("score.erase") + " [e]"}
        >
          🧽
        </button>
        <span className="text-sm text-zinc-500 ml-2">𝒮</span>
        <button
          onClick={() => {
            const v = !tie;
            if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { tie: v }));
            else setTie(v);
          }}
          className={toolBtn(tie)}
          title={t("score.tie")}
        >
          ⌒
        </button>
        <button
          onClick={() => {
            const v = !slur;
            if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { slur: v }));
            else setSlur(v);
          }}
          className={toolBtn(slur)}
          title={t("score.slur")}
        >
          ∪
        </button>
        <button
          onClick={() => {
            const cycle = [undefined, 3, 5, 6, 7];
            const v = cycle[(cycle.indexOf(tuplet) + 1) % cycle.length];
            if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { tuplet: v ?? null }));
            else setTuplet(v);
          }}
          className={toolBtn(tuplet != null)}
          title={t("score.tuplet")}
        >
          {tuplet ?? "3"}
        </button>
        <select
          value={dyn ?? ""}
          onChange={(e) => {
            const v = e.target.value || undefined;
            if (selected) commit(updateNote(score, selected.lane, selected.s, selected.p, { dyn: v ?? null }));
            else setDyn(v);
          }}
          className={inputCls}
          title={t("score.dyn")}
        >
          <option value="">{t("score.dynNone")}</option>
          {["ppp", "pp", "p", "mp", "mf", "f", "ff", "fff"].map((d) => (
            <option key={d} value={d}>{d}</option>
          ))}
        </select>
        <span className="text-sm text-zinc-500 ml-2">🔍</span>
        <button onClick={() => setZoom((z) => Math.max(0.6, Math.round((z - 0.2) * 10) / 10))} className={toolBtn(false)} title={t("score.zoomOut")}>−</button>
        <span className="text-sm text-zinc-500 w-10 text-center">{Math.round(zoom * 100)}%</span>
        <button onClick={() => setZoom((z) => Math.min(2, Math.round((z + 0.2) * 10) / 10))} className={toolBtn(false)} title={t("score.zoomIn")}>＋</button>
        <button onClick={undo} disabled={undoStack.length === 0} className="rounded border px-2 py-1 text-sm dark:border-zinc-700 disabled:opacity-40" title="Ctrl+Z">↶</button>
        <button onClick={redo} disabled={redoStack.length === 0} className="rounded border px-2 py-1 text-sm dark:border-zinc-700 disabled:opacity-40" title="Ctrl+Y">↷</button>
        <button onClick={save} className="rounded border px-4 py-2 dark:border-zinc-700" title={t("score.save") + " - Ctrl+S"}>
          {saved ? t("score.saved") : t("score.save")}
        </button>
      </div>

      {/* pistes */}
      <div className="flex gap-2 items-center flex-wrap">
        {score.lanes.map((l, li) => (
          <button
            key={li}
            onClick={() => setCursor({ lane: li, measure: 0, beat: 0 })}
            title={`${t("score.lane")} ${li + 1}`}
          >
            {li + 1}. {instrLabel(l.instrument)}
          </button>
        ))}
        <button onClick={addLane} className="rounded border px-3 py-1.5 text-sm dark:border-zinc-700" title={t("score.addLane")}>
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

      {/* portée interactive */}
      <ScoreEditor
        score={score}
        cursor={cursor}
        dur={dur}
        acc={acc}
        rest={rest}
        dot={dot}
        erase={erase}
        tie={tie}
        slur={slur}
        tuplet={tuplet}
        dyn={dyn}
        selected={selected}
        playhead={playhead}
        zoom={zoom}
        perRowOverride={score.perRow ?? 0}
        width={width}
        canvasRef={canvasRef}
        onChange={commit}
        onCursor={setCursor}
        onSelect={setSelected}
      />
    </main>
  );
}
