// src/app/partitions/page.tsx — partitions (PDF/images) du groupe :
// upload (avec ou sans morceau), étiquettes, filtre par morceau, ouverture
// via URL signée du bucket privé "partitions". Realtime.

"use client";

import { from } from "@/lib/group";
import { Suspense, useEffect, useRef, useState } from "react";
import GLink from "@/components/GLink";
import { useSearchParams } from "next/navigation";
import { loadIdentity, supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import { frDateTime } from "@/lib/format";
import { partitionSignedUrl, uploadPartition } from "@/lib/partitionUpload";
import { Partition, Track } from "@/lib/types";

export default function PartitionsPage() {
  return (
    <Suspense fallback={<main className="w-full max-w-5xl mx-auto p-4 sm:p-8" />}>
      <PartitionsInner />
    </Suspense>
  );
}

function PartitionsInner() {
  const { t } = useI18n();
  const { gpath: gp } = useGroup();
  const searchParams = useSearchParams();
  const [items, setItems] = useState<Partition[]>([]);
  const [scores, setScores] = useState<
    { id: string; title: string; track_id: string | null; updated_at: string }[]
  >([]);
  const [tracks, setTracks] = useState<Pick<Track, "id" | "title">[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [trackFilter, setTrackFilter] = useState<string>(
    () => searchParams.get("track") ?? "all"
  );

  // formulaire
  const fileRef = useRef<HTMLInputElement>(null);
  const [title, setTitle] = useState("");
  const [trackId, setTrackId] = useState<string>("");
  const [tagsInput, setTagsInput] = useState("");

  const load = () => {
    setLoading(true);
    Promise.all([
      from("partitions")
        .select("*, track:tracks!partitions_track_id_fkey(title)")
        .order("created_at", { ascending: false }),
      from("tracks").select("id, title").order("title"),
      from("scores")
        .select("id, title, track_id, updated_at")
        .order("updated_at", { ascending: false }),
    ])
      .then(([p, tr, sc]) => {
        setItems((p.data ?? []) as Partition[]);
        setTracks((tr.data ?? []) as Pick<Track, "id" | "title">[]);
        setScores((sc.data ?? []) as typeof scores);
        setLoading(false);
      })
      .catch((e) => {
        setError(String(e));
        setLoading(false);
      });
  };

  useEffect(() => {
    queueMicrotask(load);
    const ch = supabase
      .channel("partitions")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "partitions" },
        () => load()
      )
      .subscribe();
    return () => {
      supabase.removeChannel(ch);
    };
  }, []);

  const upload = async () => {
    const file = fileRef.current?.files?.[0];
    if (!file) {
      setError(t("partitions.noFile"));
      return;
    }
    if (!title.trim()) {
      setError(t("partitions.titlePh"));
      return;
    }
    setBusy(true);
    setError(null);
    const err = await uploadPartition({
      file,
      fileName: file.name,
      contentType: file.type || "application/octet-stream",
      title: title.trim(),
      trackId: trackId || null,
      tags: tagsInput
        .split(",")
        .map((s) => s.trim())
        .filter(Boolean),
      uploadedBy: loadIdentity() || null,
    });
    setBusy(false);
    if (err) {
      setError(err);
      return;
    }
    setTitle("");
    setTagsInput("");
    setTrackId("");
    if (fileRef.current) fileRef.current.value = "";
    load();
  };

  const remove = async (p: Partition) => {
    if (!window.confirm(t("partitions.deleteConfirm"))) return;
    // Supprime le fichier du bucket puis la ligne.
    await supabase.storage.from("partitions").remove([p.file_url]);
    await from("partitions").delete().eq("id", p.id);
    load();
  };

  const openPartition = async (p: Partition) => {
    const url = await partitionSignedUrl(p.file_url);
    window.open(url, "_blank");
  };

  const visible =
    trackFilter === "all"
      ? items
      : trackFilter === "none"
        ? items.filter((p) => p.track_id === null)
        : items.filter((p) => p.track_id === trackFilter);
  const allTags = [...new Set(items.flatMap((p) => p.tags ?? []))].sort();

  const inputCls = "rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700";

  return (
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-6">
      <h1 className="text-3xl font-bold">{t("partitions.title")}</h1>
      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">{t("common.loading")}</p>}

      {/* Formulaire d'upload */}
      <div className="rounded-lg border p-4 space-y-2 dark:border-zinc-800">
        <div className="grid grid-cols-1 md:grid-cols-2 gap-2">
          <input
            type="file"
            ref={fileRef}
            accept=".pdf,image/*"
            className="text-sm dark:text-zinc-300"
          />
          <input
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder={t("partitions.titlePh")}
            className={inputCls}
          />
          <select
            value={trackId}
            onChange={(e) => setTrackId(e.target.value)}
            className={inputCls}
          >
            <option value="">{t("partitions.noTrack")}</option>
            {tracks.map((tr) => (
              <option key={tr.id} value={tr.id}>
                {tr.title}
              </option>
            ))}
          </select>
          <input
            value={tagsInput}
            onChange={(e) => setTagsInput(e.target.value)}
            placeholder={t("partitions.tagsPh")}
            className={inputCls}
          />
        </div>
        <button
          onClick={upload}
          disabled={busy || !title.trim()}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          {t("common.add")}
        </button>
      </div>

      {/* Filtre par morceau */}
      <div className="flex gap-2 items-center text-sm">
        <span className="text-zinc-500">{t("partitions.trackFilter")} :</span>
        <select
          value={trackFilter}
          onChange={(e) => setTrackFilter(e.target.value)}
          className="rounded border p-1.5 bg-white dark:bg-zinc-900 dark:border-zinc-700"
        >
          <option value="all">{t("partitions.allTracks")}</option>
          <option value="none">{t("partitions.noTrack")}</option>
          {tracks.map((tr) => (
            <option key={tr.id} value={tr.id}>
              {tr.title}
            </option>
          ))}
        </select>
      </div>

      {/* Liste */}
      <ul className="space-y-2">
        {visible.map((p) => (
          <li
            key={p.id}
            className="rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3"
          >
            <div className="flex items-center gap-3">
              <div className="flex-1">
                <button
                  onClick={() => openPartition(p)}
                  className="font-medium text-blue-600 hover:underline"
                  title={t("partitions.open")}
                >
                  📄 {p.title}
                </button>
                <div className="text-xs text-zinc-500">
                  {t("partitions.createdOn")} {frDateTime(p.created_at)}
                  {p.track_id ? (
                    <>
                      {" · "}
                      <GLink
                        href={`/tracks/${p.track_id}`}
                        className="text-blue-600 hover:underline"
                      >
                        {p.track?.title ?? "…"}
                      </GLink>
                    </>
                  ) : (
                    ` · ${t("partitions.noTrack")}`
                  )}
                </div>
                {(p.tags ?? []).length > 0 && (
                  <div className="mt-1 flex gap-1 flex-wrap">
                    {(p.tags ?? []).map((tag) => (
                      <span
                        key={tag}
                        className="rounded bg-indigo-100 px-2 py-0.5 text-xs text-indigo-800 dark:bg-indigo-950 dark:text-indigo-200"
                      >
                        #{tag}
                      </span>
                    ))}
                  </div>
                )}
              </div>
              <button
                onClick={() => remove(p)}
                className="text-xs text-red-500"
                title={t("common.delete")}
              >
                🗑
              </button>
            </div>
          </li>
        ))}
        {!loading && visible.length === 0 && (
          <li className="text-sm text-zinc-500">{t("partitions.empty")}</li>
        )}
      </ul>
      {allTags.length > 0 && (
        <p className="text-xs text-zinc-500">
          {allTags.map((tag) => `#${tag}`).join(" ")}
        </p>
      )}

      {/* Partitions écrites (éditeur piano-roll) */}
      <section className="space-y-2">
        <div className="flex items-center gap-3">
          <h2 className="text-xl font-semibold">{t("score.section")}</h2>
          <GLink
            href={`/score${trackFilter !== "all" && trackFilter !== "none" ? `?track=${trackFilter}` : ""}`}
            className="rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
          >
            {t("score.newScore")}
          </GLink>
        </div>
        <ul className="space-y-2">
          {scores.map((s) => (
            <li
              key={s.id}
              className="rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3 flex items-center gap-3"
            >
              <GLink
                href={`/score?id=${s.id}`}
                className="font-medium text-blue-600 hover:underline"
              >
                🎹 {s.title}
              </GLink>
              <span className="text-xs text-zinc-500">
                {frDateTime(s.updated_at)}
                {s.track_id ? ` · ${tracks.find((tr) => tr.id === s.track_id)?.title ?? ""}` : ""}
              </span>
              <button
                onClick={async () => {
                  if (!window.confirm(t("partitions.deleteConfirm"))) return;
                  await from("scores").delete().eq("id", s.id);
                  load();
                }}
                className="ml-auto text-xs text-red-500"
                title={t("common.delete")}
              >
                🗑
              </button>
            </li>
          ))}
          {!loading && scores.length === 0 && (
            <li className="text-sm text-zinc-500">{t("score.empty")}</li>
          )}
        </ul>
      </section>
    </main>
  );
}
