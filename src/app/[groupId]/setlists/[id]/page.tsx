// src/app/setlists/[id]/page.tsx

"use client";

import { useGroup } from "@/lib/groupContext";

import { from, groupPayload } from "@/lib/group";
import { useEffect, useState } from "react";
import { useParams, useRouter } from "next/navigation";
import GLink from "@/components/GLink";

import { fmtDuration, frDate } from "@/lib/format";
import { Setlist, SetlistItem, Track } from "@/lib/types";

export default function SetlistDetailPage() {
  const { gpath: gp } = useGroup();
  const { id } = useParams<{ id: string }>();
  const router = useRouter();

  const [setlist, setSetlist] = useState<Setlist | null>(null);
  const [items, setItems] = useState<SetlistItem[]>([]);
  const [tracks, setTracks] = useState<Track[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [addTrackId, setAddTrackId] = useState("");
  const [dragIndex, setDragIndex] = useState<number | null>(null);
  const [notesDraft, setNotesDraft] = useState<Record<string, string>>({});
  const [keyDraft, setKeyDraft] = useState<Record<string, string>>({});
  const [capoDraft, setCapoDraft] = useState<Record<string, string>>({});
  const [copied, setCopied] = useState(false);

  const load = async () => {
    const { data: sl, error: e1 } = await from("setlists")
      .select("id, name, created_at")
      .eq("id", id)
      .single();
    if (e1) {
      setError(e1.message);
      setLoading(false);
      return;
    }
    setSetlist(sl as Setlist);

    const { data: its, error: e2 } = await from("setlist_items")
      .select(
        `id, setlist_id, track_id, position, notes, key_signature, capo,
         track:tracks!setlist_items_track_id_fkey(id, title, recording_date, file_url, status, duration)`
      )
      .eq("setlist_id", id)
      .order("position", { ascending: true });
    if (e2) setError(e2.message);
    else setItems((its as unknown as SetlistItem[]) || []);

    const { data: trs, error: e3 } = await from("tracks")
      .select("id, title, recording_date, file_url, status, version_label, duration")
      .order("recording_date", { ascending: false });
    if (e3) setError(e3.message);
    else setTracks((trs as Track[]) || []);

    setLoading(false);
  };

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect
    load();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);

  const totalDuration = items.reduce((acc, it) => acc + (it.track?.duration ?? 0), 0);

  const persistOrder = async (ordered: SetlistItem[]) => {
    setItems(ordered);
    await Promise.all(
      ordered.map((it, i) =>
        from("setlist_items").update({ position: i }).eq("id", it.id)
      )
    );
  };

  const onDrop = async (targetIndex: number) => {
    if (dragIndex === null || dragIndex === targetIndex) return;
    const next = [...items];
    const [moved] = next.splice(dragIndex, 1);
    next.splice(targetIndex, 0, moved);
    setDragIndex(null);
    await persistOrder(next);
  };

  const addTrack = async () => {
    if (!addTrackId) return;
    const { data, error: err } = await from("setlist_items")
      .insert(groupPayload("setlist_items", { setlist_id: id, track_id: addTrackId, position: items.length }))
      .select(
        `id, setlist_id, track_id, position, notes, key_signature, capo,
         track:tracks!setlist_items_track_id_fkey(id, title, recording_date, file_url, status, duration)`
      )
      .single();
    if (err) setError(err.message);
    else {
      setItems([...items, data as unknown as SetlistItem]);
      setAddTrackId("");
    }
  };

  const removeItem = async (itemId: string) => {
    await from("setlist_items").delete().eq("id", itemId);
    const remaining = items.filter((it) => it.id !== itemId);
    await persistOrder(remaining);
  };

  const saveNotes = async (itemId: string) => {
    const notes = (notesDraft[itemId] ?? "").trim() || null;
    await from("setlist_items").update({ notes }).eq("id", itemId);
    setItems(items.map((it) => (it.id === itemId ? { ...it, notes } : it)));
  };

  const saveMeta = async (itemId: string) => {
    const key = (keyDraft[itemId] ?? "").trim() || null;
    const capoRaw = (capoDraft[itemId] ?? "").trim();
    const capo = capoRaw ? Number(capoRaw) : null;
    await from("setlist_items")
      .update({ key_signature: key, capo })
      .eq("id", itemId);
    setItems(
      items.map((it) => (it.id === itemId ? { ...it, key_signature: key, capo } : it))
    );
  };

  const duplicate = async () => {
    if (!setlist) return;
    const { data: sl, error: e1 } = await from("setlists")
      .insert(groupPayload("setlists", { name: `${setlist.name} (copie)` }))
      .select("id")
      .single();
    if (e1 || !sl) {
      setError(e1?.message ?? "Duplication impossible");
      return;
    }
    const { error: e2 } = await from("setlist_items").insert(groupPayload("setlist_items", 
      items.map((it, i) => ({
        setlist_id: sl.id,
        track_id: it.track_id,
        position: i,
        notes: it.notes,
        key_signature: it.key_signature ?? null,
        capo: it.capo ?? null,
      })))
    );
    if (e2) setError(e2.message);
    else router.push(gp(`/setlists/${sl.id}`));
  };

  const copyLink = async () => {
    try {
      await navigator.clipboard.writeText(window.location.href);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      setError("Presse-papiers indisponible.");
    }
  };

  const move = async (index: number, dir: -1 | 1) => {
    const target = index + dir;
    if (target < 0 || target >= items.length) return;
    const next = [...items];
    [next[index], next[target]] = [next[target], next[index]];
    await persistOrder(next);
  };

  const exportText = () => {
    if (!setlist) return;
    const lines = [
      `Setlist : ${setlist.name}`,
      `Durée totale : ${fmtDuration(totalDuration)}`,
      "",
      ...items.map((it, i) => {
        const d = it.track?.duration ? ` (${fmtDuration(it.track.duration)})` : "";
        const k = it.key_signature ? ` [${it.key_signature}]` : "";
        const c = it.capo != null ? ` (capo ${it.capo})` : "";
        const n = it.notes ? ` — ${it.notes}` : "";
        return `${i + 1}. ${it.track?.title ?? "?"}${d}${k}${c}${n}`;
      }),
    ];
    const blob = new Blob([lines.join("\n")], { type: "text/plain;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `${setlist.name.replace(/[^\w-]+/g, "-")}.txt`;
    a.click();
    URL.revokeObjectURL(a.href);
  };

  if (loading)
    return (
      <main className="w-full max-w-5xl mx-auto p-4 sm:p-8">
        <div className="h-6 w-48 animate-pulse rounded bg-zinc-200 dark:bg-zinc-800" />
      </main>
    );
  if (error || !setlist)
    return (
      <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-4">
        <GLink href="/setlists" className="text-blue-600 text-sm">
          ← Setlists
        </GLink>
        <p className="text-red-600">Erreur : {error ?? "setlist introuvable"}</p>
      </main>
    );

  // Morceaux ayant déjà leur dernière version (triés par titre)
  const latestByTitle = tracks.reduce<Record<string, Track>>((acc, t) => {
    if (!acc[t.title] || new Date(t.recording_date) > new Date(acc[t.title].recording_date))
      acc[t.title] = t;
    return acc;
  }, {});
  const addable = Object.values(latestByTitle)
    .filter((t) => !items.some((it) => it.track_id === t.id))
    .sort((a, b) => a.title.localeCompare(b.title));

  return (
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-6">
      <GLink href="/setlists" className="text-blue-600 text-sm">
        ← Setlists
      </GLink>
      <div className="flex items-center gap-3 flex-wrap">
        <h1 className="text-2xl font-bold">{setlist.name}</h1>
        <span className="text-sm text-zinc-500">
          {items.length} morceau{items.length > 1 ? "x" : ""} · {fmtDuration(totalDuration)}
        </span>
        <div className="ml-auto flex gap-2 no-print">
          <button
            onClick={copyLink}
            className="rounded border px-3 py-1.5 text-sm dark:border-zinc-700"
          >
            {copied ? "Lien copié ✓" : "Copier le lien"}
          </button>
          <button
            onClick={duplicate}
            className="rounded border px-3 py-1.5 text-sm dark:border-zinc-700"
          >
            Dupliquer
          </button>
          <button
            onClick={() => window.print()}
            className="rounded border px-3 py-1.5 text-sm dark:border-zinc-700"
          >
            Imprimer
          </button>
          <button
            onClick={exportText}
            className="rounded border px-3 py-1.5 text-sm dark:border-zinc-700"
          >
            Exporter (.txt)
          </button>
        </div>
      </div>

      {/* Ajout d'un morceau */}
      <div className="flex gap-2">
        <select
          value={addTrackId}
          onChange={(e) => setAddTrackId(e.target.value)}
          className="flex-1 rounded border p-2 bg-white dark:bg-zinc-900 dark:border-zinc-700"
        >
          <option value="">+ Ajouter un morceau…</option>
          {addable.map((t) => (
            <option key={t.id} value={t.id}>
              {t.title} ({frDate(t.recording_date)})
            </option>
          ))}
        </select>
        <button
          onClick={addTrack}
          disabled={!addTrackId}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          Ajouter
        </button>
      </div>

      {items.length === 0 && (
        <p className="text-sm text-zinc-500">
          Setlist vide — ajoute des morceaux ci-dessus. Glisse-dépose pour réordonner.
        </p>
      )}

      <ol className="space-y-2">
        {items.map((it, i) => (
          <li
            key={it.id}
            draggable
            onDragStart={() => setDragIndex(i)}
            onDragOver={(e) => e.preventDefault()}
            onDrop={() => onDrop(i)}
            className={`flex items-start gap-3 rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3 ${
              dragIndex === i ? "opacity-50" : ""
            }`}
          >
            <span className="w-6 text-center font-semibold text-zinc-400">{i + 1}</span>
            <div className="flex-1 space-y-1">
              <div className="flex items-center gap-2 flex-wrap">
                <GLink href={`/tracks/${it.track_id}`} className="font-medium hover:underline">
                  {it.track?.title ?? "?"}
                </GLink>
                {it.track?.duration ? (
                  <span className="text-xs text-zinc-500">{fmtDuration(it.track.duration)}</span>
                ) : null}
              </div>
              <input
                value={notesDraft[it.id] ?? it.notes ?? ""}
                placeholder="Note de transition (intro, transition…)"
                onChange={(e) =>
                  setNotesDraft({ ...notesDraft, [it.id]: e.target.value })
                }
                onBlur={() => saveNotes(it.id)}
                className="w-full rounded border px-2 py-1 text-xs dark:bg-zinc-900 dark:border-zinc-700"
              />
              <div className="flex gap-2 no-print">
                <input
                  value={keyDraft[it.id] ?? it.key_signature ?? ""}
                  placeholder="Tonalité (ex. Mi m)"
                  onChange={(e) =>
                    setKeyDraft({ ...keyDraft, [it.id]: e.target.value })
                  }
                  onBlur={() => saveMeta(it.id)}
                  className="w-32 rounded border px-2 py-1 text-xs dark:bg-zinc-900 dark:border-zinc-700"
                />
                <input
                  type="number"
                  min="0"
                  max="12"
                  value={capoDraft[it.id] ?? (it.capo != null ? String(it.capo) : "")}
                  placeholder="Capo"
                  onChange={(e) =>
                    setCapoDraft({ ...capoDraft, [it.id]: e.target.value })
                  }
                  onBlur={() => saveMeta(it.id)}
                  className="w-20 rounded border px-2 py-1 text-xs dark:bg-zinc-900 dark:border-zinc-700"
                />
                {(it.key_signature || it.capo != null) && (
                  <span className="self-center text-xs text-zinc-500">
                    {it.key_signature ?? ""}
                    {it.capo != null ? ` · capo ${it.capo}` : ""}
                  </span>
                )}
              </div>
            </div>
            <div className="flex flex-col gap-1">
              <button
                onClick={() => move(i, -1)}
                disabled={i === 0}
                className="rounded border px-2 text-xs disabled:opacity-30 dark:border-zinc-700"
                title="Monter"
              >
                ↑
              </button>
              <button
                onClick={() => move(i, 1)}
                disabled={i === items.length - 1}
                className="rounded border px-2 text-xs disabled:opacity-30 dark:border-zinc-700"
                title="Descendre"
              >
                ↓
              </button>
              <button
                onClick={() => removeItem(it.id)}
                className="rounded border px-2 text-xs text-red-600 dark:border-zinc-700"
                title="Retirer"
              >
                ✕
              </button>
            </div>
          </li>
        ))}
      </ol>
    </main>
  );
}
