// src/app/tracks/[id]/page.tsx

"use client";

import { useEffect, useRef, useState } from "react";
import { useParams } from "next/navigation";
import { supabase, trackUrl } from "@/lib/supabase";
import { useRouter } from "next/navigation";

// ---------------------------------------------------------------------------
// Filtre global : ignore les AbortError émis par le fetch interne de wavesurfer
// lors du destroy(). Nécessaire en dev à cause du double-montage de StrictMode.
// À retirer pour la production.
// ---------------------------------------------------------------------------
if (typeof window !== "undefined" && !(window as any).__abortFilterInstalled) {
  (window as any).__abortFilterInstalled = true;
  const original = window.onunhandledrejection;
  window.onunhandledrejection = (event: PromiseRejectionEvent) => {
    const r = event.reason as { name?: string; stack?: string } | undefined;
    if (
      r?.name === "AbortError" &&
      typeof r.stack === "string" &&
      r.stack.includes("wavesurfer")
    ) {
      event.preventDefault();
      return;
    }
    if (original) original.call(window, event);
  };
}

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------
type Member = { id: string; name: string };
type CommentType = { id: string; name: string };

type CommentRow = {
  id: string;
  parent_comment_id: string | null;
  content: string;
  timestamp: string | null;
  created_at: string;
  author: { name: string } | null;
  types: { type: { name: string } | null }[];
  recipients: { member: { name: string } | null }[];
};

// ---------------------------------------------------------------------------
// Helpers temps
// ---------------------------------------------------------------------------
const fmt = (sec: number) => {
  sec = Math.max(0, Math.round(sec));
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
};

const tsToSec = (ts: string) => {
  const [m, s] = ts.split(":").map(Number);
  return (m || 0) * 60 + (s || 0);
};

// ---------------------------------------------------------------------------
// Composant
// ---------------------------------------------------------------------------
export default function TrackPage() {
  const { id } = useParams<{ id: string }>();

  // Données
  const [track, setTrack] = useState<{
    title: string;
    recording_date: string;
    file_url: string;
  } | null>(null);
  const [comments, setComments] = useState<CommentRow[]>([]);
  const [members, setMembers] = useState<Member[]>([]);
  const [types, setTypes] = useState<CommentType[]>([]);
  const [duration, setDuration] = useState(0);

  // Refs wavesurfer
  const wsRef = useRef<any>(null);
  const containerRef = useRef<HTMLDivElement>(null);
  const zoomRef = useRef(0);
  const markersHostRef = useRef<HTMLDivElement | null>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);

  // État du formulaire
  const [identity, setIdentity] = useState<string>("");
  const [draft, setDraft] = useState("");
  const [draftTime, setDraftTime] = useState<string | null>(null);
  const [draftTypes, setDraftTypes] = useState<string[]>([]);
  const [draftRecipients, setDraftRecipients] = useState<string[]>([]);
  const [replyTo, setReplyTo] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);


  const router = useRouter();
  const [versions, setVersions] = useState<
    { id: string; recording_date: string }[]
  >([]);

  // -------------------------------------------------------------------------
  // Chargement des données
  // -------------------------------------------------------------------------
  useEffect(() => {
    supabase
      .from("tracks")
      .select("title, recording_date, file_url")
      .eq("id", id)
      .single()
      .then(({ data }) => {
        setTrack(data);
        // Charge toutes les versions du même titre
        if (data) {
          supabase
            .from("tracks")
            .select("id, recording_date")
            .eq("title", data.title)
            .order("recording_date", { ascending: false })
            .then(({ data: vs }) => setVersions(vs || []));
        }
      });

    supabase
      .from("members")
      .select("*")
      .then(({ data }) => setMembers(data || []));

    supabase
      .from("comment_types")
      .select("*")
      .then(({ data }) => setTypes(data || []));

    loadComments();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);

  const loadComments = async () => {
    const { data, error } = await supabase
      .from("comments")
      .select(`
        *,
        author:members!comments_author_id_fkey(name),
        types:comment_types_junction(type:comment_types(name)),
        recipients:comment_recipients_junction(member:members!comment_recipients_junction_member_id_fkey(name))
      `)
      .eq("track_id", id)
      .order("created_at", { ascending: true });

    if (error) console.error("loadComments error:", error);
    setComments((data as unknown as CommentRow[]) || []);
  };


  // -------------------------------------------------------------------------
  // Initialisation wavesurfer
  // -------------------------------------------------------------------------
  useEffect(() => {
    if (!track || !containerRef.current || wsRef.current) return;

    let cancelled = false;
    let ws: any = null;
    const container = containerRef.current;

    const onWheel = (e: WheelEvent) => {
      if (!ws || !ws.getDuration()) return;
      e.preventDefault();
      if (zoomRef.current === 0)
        zoomRef.current = container.clientWidth / ws.getDuration();
      const factor = e.deltaY > 0 ? 1 / 1.3 : 1.3;
      zoomRef.current = Math.min(Math.max(zoomRef.current * factor, 5), 2000);
      ws.zoom(zoomRef.current);
    };

    const onContextMenu = (e: MouseEvent) => {
      if (!ws || !ws.getDuration()) return;
      e.preventDefault();
      const rect = container.getBoundingClientRect();
      const frac = (e.clientX - rect.left) / rect.width;
      const t = Math.max(0, Math.min(1, frac)) * ws.getDuration();
      setDraftTime(fmt(t));
      setReplyTo(null);
      setTimeout(() => textareaRef.current?.focus(), 0);
    };

    Promise.all([
      import("wavesurfer.js"),
      import("wavesurfer.js/dist/plugins/timeline.esm.js"),
      import("wavesurfer.js/dist/plugins/hover.esm.js"),
    ]).then(([WaveSurferMod, TimelineMod, HoverMod]) => {
      if (cancelled || !container.isConnected) return;

      const WaveSurfer = WaveSurferMod.default;
      const Timeline = TimelineMod.default;
      const Hover = HoverMod.default;

      ws = WaveSurfer.create({
        container,
        height: 100,
        waveColor: "#94a3b8",
        progressColor: "#4f46e5",
        cursorColor: "#4f46e5",
        barWidth: 2,
        barGap: 2,
        barRadius: 3,
        plugins: [
          Timeline.create({
            height: 20,
            formatTimeCallback: (sec: number) => fmt(sec),
          }),
          Hover.create({
            lineColor: "#a5b4fc",
            labelColor: "#312e81",
            labelBackground: "#eef2ff",
            formatTimeCallback: (sec: number) => fmt(sec),
          }),
        ],
      });

      ws.on("error", () => {});

      ws.on("ready", () => {
        setDuration(ws.getDuration());

        try {
          const wrapper = ws.renderer?.wrapper as HTMLDivElement | undefined;
          if (wrapper && !markersHostRef.current) {
            const host = document.createElement("div");
            host.style.position = "absolute";
            host.style.inset = "0";
            host.style.pointerEvents = "none";
            wrapper.style.position = wrapper.style.position || "relative";
            wrapper.appendChild(host);
            markersHostRef.current = host;

            // Force un re-render pour que le useEffect des marqueurs
            // s'exécute avec le host désormais disponible.
            setComments((prev) => [...prev]);
          }
        } catch {
          /* marqueurs optionnels */
        }
      });

      ws.load(trackUrl(track.file_url));
      wsRef.current = ws;

      container.addEventListener("wheel", onWheel, { passive: false });
      container.addEventListener("contextmenu", onContextMenu);
    });

    return () => {
      cancelled = true;
      container?.removeEventListener("wheel", onWheel);
      container?.removeEventListener("contextmenu", onContextMenu);
      markersHostRef.current?.remove();
      markersHostRef.current = null;

      const instance = ws;
      ws = null;
      wsRef.current = null;
      zoomRef.current = 0;

      if (instance) {
        // Neutralise le fetch pendant la durée du destroy pour avaler les AbortError
        const originalFetch = window.fetch;
        window.fetch = function (...args) {
          const promise = originalFetch.apply(this, args);
          return promise.catch((err: any) => {
            if (err?.name === "AbortError") {
              // Renvoie une réponse vide factice au lieu de laisser l'erreur remonter
              return new Response("", { status: 499 });
            }
            throw err;
          });
        };

        queueMicrotask(() => {
          try {
            instance.destroy();
          } catch {
            /* ignorer */
          } finally {
            // Restaure fetch au tick suivant
            setTimeout(() => {
              window.fetch = originalFetch;
            }, 0);
          }
        });
      }
    };
  }, [track]);

  // -------------------------------------------------------------------------
  // Marqueurs SoundCloud-like
  // -------------------------------------------------------------------------
  useEffect(() => {
    const host = markersHostRef.current;
    if (!host || !duration) return;

    host.innerHTML = "";
    comments
      .filter((c) => !c.parent_comment_id && c.timestamp)
      .forEach((c) => {
        const btn = document.createElement("button");
        const left = (tsToSec(c.timestamp!) / duration) * 100;

        btn.style.position = "absolute";
        btn.style.left = `${left}%`;
        btn.style.top = "50%";
        btn.style.transform = "translate(-50%, -50%)";
        btn.style.pointerEvents = "auto";
        btn.title = `${c.author?.name ?? "?"} : ${c.content.slice(0, 60)}`;
        btn.style.width = "12px";
        btn.style.height = "12px";
        btn.style.borderRadius = "9999px";
        btn.style.backgroundColor = "#4f46e5";
        btn.style.border = "2px solid white";
        btn.style.cursor = "pointer";
        btn.style.zIndex = "10";

        btn.onclick = (ev) => {
          ev.stopPropagation();
          const w = wsRef.current;
          if (!w) return;
          w.setTime(tsToSec(c.timestamp!));
          w.play();
        };

        host.appendChild(btn);
      });
  }, [comments, duration]);

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------
  const seekTo = (ts: string) => {
    const ws = wsRef.current;
    if (!ws) return;
    ws.setTime(tsToSec(ts));
    ws.play();
  };

  const post = async () => {
    if (!draft.trim() || !identity || busy) return;
    setBusy(true);

    const { data: inserted, error } = await supabase
      .from("comments")
      .insert({
        track_id: id,
        author_id: identity,
        content: draft,
        parent_comment_id: replyTo,
        timestamp: draftTime,
      })
      .select("id")
      .single();

    if (error) {
      alert(error.message);
      setBusy(false);
      return;
    }

    for (const t of draftTypes) {
      const { error: e1 } = await supabase
        .from("comment_types_junction")
        .insert({ comment_id: inserted.id, type_id: t });
      if (e1) console.error("type insert error:", e1);
    }
    for (const r of draftRecipients) {
      const { error: e2 } = await supabase
        .from("comment_recipients_junction")
        .insert({ comment_id: inserted.id, member_id: r });
      if (e2) console.error("recipient insert error:", e2);
    }

    setDraft("");
    setDraftTypes([]);
    setDraftRecipients([]);
    setReplyTo(null);
    setDraftTime(null);
    setBusy(false);
    loadComments();
  };

  if (!track) return <p className="p-8">Chargement…</p>;

  const renderContent = (text: string) =>
    text.split(/(#\d{1,2}:\d{2})/g).map((part, i) =>
      part.match(/^#\d{1,2}:\d{2}$/) ? (
        <button
          key={i}
          className="text-blue-600 underline"
          onClick={() => seekTo(part.slice(1))}
        >
          {part}
        </button>
      ) : (
        <span key={i}>{part}</span>
      )
    );

  const roots = comments.filter((c) => !c.parent_comment_id);
  const repliesOf = (cid: string) =>
    comments.filter((c) => c.parent_comment_id === cid);

  // -------------------------------------------------------------------------
  // Rendu
  // -------------------------------------------------------------------------
  return (
    <main className="max-w-3xl mx-auto p-8 space-y-6">
      <a href="/" className="text-blue-600 text-sm">
        ← Retour
      </a>
      <h1 className="text-2xl font-bold">{track.title}</h1>
      <p className="text-zinc-500">
        Enregistré le{" "}
        {new Date(track.recording_date).toLocaleDateString("fr-BE")}
      </p>

      {/* Sélecteur de version */}
      {versions.length > 1 && (
        <div className="flex items-center gap-2">
          <label className="text-sm text-zinc-500">Version :</label>
          <select
            value={id}
            onChange={(e) => router.push(`/tracks/${e.target.value}`)}
            className="rounded border px-3 py-1.5 text-sm bg-white"
          >
            {versions.map((v) => (
              <option key={v.id} value={v.id}>
                {new Date(v.recording_date).toLocaleDateString("fr-BE")}
                {v.id === id ? " (actuelle)" : ""}
              </option>
            ))}
          </select>
        </div>
      )}

      {/* Waveform + timeline */}
      <div className="border rounded-lg p-4 overflow-x-auto">
        <div ref={containerRef} className="min-w-full" />
        <p className="text-xs text-zinc-400 mt-2">
          Molette = zoom · clic = navigation · clic droit = commenter à ce
          timing
        </p>
      </div>

      <div className="flex gap-2">
        <button
          onClick={() => wsRef.current?.playPause()}
          className="rounded bg-blue-600 px-4 py-2 text-white"
        >
          ▶ / ⏸
        </button>
        <button
          onClick={() => {
            zoomRef.current = 0;
            wsRef.current?.zoom(0);
          }}
          className="rounded border px-4 py-2"
        >
          Dézoomer
        </button>
      </div>

      {/* Sélection identité */}
      <div className="flex items-center gap-2 flex-wrap">
        <span className="text-sm font-medium">Je suis :</span>
        {members.map((m) => (
          <label key={m.id} className="flex items-center gap-1 text-sm">
            <input
              type="radio"
              name="identity"
              checked={identity === m.id}
              onChange={() => setIdentity(m.id)}
            />
            {m.name}
          </label>
        ))}
      </div>

      {/* Formulaire commentaire */}
      <div className="border rounded-lg p-4 space-y-3">
        {replyTo && (
          <p className="text-xs text-zinc-500">
            Réponse à un commentaire —{" "}
            <button className="text-blue-600" onClick={() => setReplyTo(null)}>
              annuler
            </button>
          </p>
        )}
        {draftTime && (
          <p className="text-xs text-zinc-500">
            Ancré à{" "}
            <button
              className="text-blue-600 underline"
              onClick={() => seekTo(draftTime)}
            >
              #{draftTime}
            </button>{" "}
            —{" "}
            <button className="text-red-600" onClick={() => setDraftTime(null)}>
              retirer
            </button>
          </p>
        )}

        <textarea
          ref={textareaRef}
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          placeholder="Ton commentaire… (tu peux inclure #mm:ss)"
          className="w-full rounded border p-2"
        />

        <div className="flex flex-wrap gap-3 text-sm">
          {types.map((t) => (
            <label key={t.id} className="flex items-center gap-1">
              <input
                type="checkbox"
                checked={draftTypes.includes(t.id)}
                onChange={(e) =>
                  setDraftTypes(
                    e.target.checked
                      ? [...draftTypes, t.id]
                      : draftTypes.filter((x) => x !== t.id)
                  )
                }
              />
              {t.name}
            </label>
          ))}
        </div>

        <div className="flex flex-wrap gap-3 text-sm">
          {members.map((m) => (
            <label key={m.id} className="flex items-center gap-1">
              <input
                type="checkbox"
                checked={draftRecipients.includes(m.id)}
                onChange={(e) =>
                  setDraftRecipients(
                    e.target.checked
                      ? [...draftRecipients, m.id]
                      : draftRecipients.filter((x) => x !== m.id)
                  )
                }
              />
              → {m.name}
            </label>
          ))}
        </div>

        <button
          onClick={post}
          disabled={!identity || busy}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          {replyTo ? "Répondre" : "Commenter"}
        </button>
      </div>

      {/* Liste des commentaires */}
      <div className="space-y-4">
        {roots.map((c) => (
          <div key={c.id} className="border rounded-lg p-4">
            <p className="text-sm text-zinc-500">
              <strong>{c.author?.name ?? "?"}</strong> ·{" "}
              {new Date(c.created_at).toLocaleString("fr-BE")}
            </p>

            {c.timestamp && (
              <button
                className="mt-1 text-xs text-blue-600 underline"
                onClick={() => seekTo(c.timestamp!)}
              >
                ⏱ #{c.timestamp}
              </button>
            )}

            <p className="mt-1">{renderContent(c.content)}</p>

            {c.types?.length > 0 && (
              <div className="mt-2 flex gap-2 flex-wrap">
                {c.types.map((t, i) => (
                  <span
                    key={i}
                    className="rounded bg-zinc-200 px-2 py-0.5 text-xs"
                  >
                    {t.type?.name}
                  </span>
                ))}
              </div>
            )}

            {c.recipients?.length > 0 && (
              <div className="mt-1 flex gap-2 flex-wrap">
                {c.recipients.map((r, i) => (
                  <span
                    key={i}
                    className="rounded bg-blue-100 px-2 py-0.5 text-xs"
                  >
                    → {r.member?.name}
                  </span>
                ))}
              </div>
            )}

            <button
              className="mt-2 text-xs text-blue-600"
              onClick={() => setReplyTo(c.id)}
            >
              Répondre
            </button>

            <div className="mt-3 ml-4 space-y-2 border-l-2 pl-3">
              {repliesOf(c.id).map((r) => (
                <div key={r.id}>
                  <p className="text-xs text-zinc-500">
                    <strong>{r.author?.name ?? "?"}</strong> ·{" "}
                    {new Date(r.created_at).toLocaleString("fr-BE")}
                  </p>
                  <p className="text-sm">{renderContent(r.content)}</p>
                </div>
              ))}
            </div>
          </div>
        ))}
      </div>
    </main>
  );
}
