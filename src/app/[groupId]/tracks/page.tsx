// src/app/page.tsx

"use client";

import { from } from "@/lib/group";
import { useEffect, useState } from "react";
import GLink from "@/components/GLink";
import { trackSignedUrl } from "@/lib/supabase";
import { frDate } from "@/lib/format";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import { Track, TRACK_STATUSES, statusBadge } from "@/lib/types";
import { TrackCardSkeleton } from "@/components/Skeleton";

export default function Home() {
  const { t } = useI18n();
  const { gpath: gp } = useGroup();
  const [tracks, setTracks] = useState<Track[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [urls, setUrls] = useState<Record<string, string>>({});
  const [query, setQuery] = useState("");
  const [statusFilter, setStatusFilter] = useState<string>("all");
  const [tagFilter, setTagFilter] = useState<string>("all");

  useEffect(() => {
    from("tracks")
      .select(
        "id, title, recording_date, file_url, status, version_label, key_signature, capo, tags"
      )
      .order("recording_date", { ascending: false })
      .then(({ data, error }) => {
        if (error) setError(error.message);
        else setTracks((data as Track[]) || []);
        setLoading(false);
      });
  }, []);

  // Résout les URLs signées pour toutes les versions affichées (une seule fois chacune)
  useEffect(() => {
    let cancelled = false;
    const missing = tracks.filter((t) => !urls[t.file_url]);
    if (missing.length === 0) return;
    Promise.all(
      missing.map(async (t) => [t.file_url, await trackSignedUrl(t.file_url)] as const)
    ).then((entries) => {
      if (cancelled) return;
      setUrls((prev) => {
        const next = { ...prev };
        let changed = false;
        for (const [k, v] of entries) {
          if (!next[k]) {
            next[k] = v;
            changed = true;
          }
        }
        return changed ? next : prev;
      });
    });
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracks]);

  // Recherche plein texte (titre, tag, tonalité) + filtres statut/tag
  const q = query.trim().toLowerCase();
  const filtered = tracks.filter((t) => {
    if (statusFilter !== "all" && (t.status ?? "draft") !== statusFilter) return false;
    if (tagFilter !== "all" && !(t.tags ?? []).includes(tagFilter)) return false;
    if (!q) return true;
    return (
      t.title.toLowerCase().includes(q) ||
      (t.key_signature ?? "").toLowerCase().includes(q) ||
      (t.tags ?? []).some((tag) => tag.toLowerCase().includes(q))
    );
  });

  const allTags = [...new Set(filtered.flatMap((t) => t.tags ?? []))].sort();

  // Regroupe les versions par titre de morceau
  const byTitle = filtered.reduce<Record<string, Track[]>>((acc, t) => {
    (acc[t.title] ||= []).push(t);
    return acc;
  }, {});

  // Trie les versions de chaque morceau par date décroissante
  Object.values(byTitle).forEach((versions) => {
    versions.sort(
      (a, b) =>
        new Date(b.recording_date).getTime() - new Date(a.recording_date).getTime()
    );
  });

  return (
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-10">
        <h1 className="text-3xl font-bold">{t("home.title")}</h1>

        <div className="flex gap-2 flex-wrap items-center">
          <input
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={t("home.search")}
            className="rounded border px-3 py-1.5 text-sm flex-1 min-w-48 dark:bg-zinc-900 dark:border-zinc-700"
          />
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="rounded border p-1.5 text-sm bg-white dark:bg-zinc-900 dark:border-zinc-700"
            title={t("home.filterStatus")}
          >
            <option value="all">{t("home.allStatuses")}</option>
            {TRACK_STATUSES.map((s) => (
              <option key={s.value} value={s.value}>
                {t(`home.statuses.${s.value}`)}
              </option>
            ))}
          </select>
          <select
            value={tagFilter}
            onChange={(e) => setTagFilter(e.target.value)}
            className="rounded border p-1.5 text-sm bg-white dark:bg-zinc-900 dark:border-zinc-700"
            title={t("home.filterTag")}
          >
            <option value="all">{t("home.allTags")}</option>
            {allTags.map((tag) => (
              <option key={tag} value={tag}>
                {tag}
              </option>
            ))}
          </select>
        </div>

        {loading && (
          <div className="space-y-6">
            {[0, 1, 2].map((i) => (
              <section key={i} className="space-y-3">
                <div className="h-6 w-48 animate-pulse rounded bg-zinc-200 dark:bg-zinc-800" />
                <TrackCardSkeleton />
              </section>
            ))}
          </div>
        )}

        {error && <p className="text-red-600">{t("home.error", { msg: error ?? "" })}</p>}

        {!loading && !error && tracks.length === 0 && (
          <div className="rounded-lg border border-dashed p-8 text-center text-zinc-500">
            <p>{t("home.empty")}</p>
            <GLink
              href="/upload"
              className="mt-3 inline-block rounded bg-blue-600 px-4 py-2 text-white hover:bg-blue-700"
            >
              {t("home.uploadFirst")}
            </GLink>
          </div>
        )}

        {!loading &&
          !error &&
          Object.entries(byTitle).map(([title, versions]) => {
            const latest = versions[0];
            const latestUrl = urls[latest.file_url];
            return (
              <section key={title} className="space-y-3">
                <div className="flex items-center gap-3">
                  <h2 className="text-xl font-semibold">{title}</h2>
                  {latest.status && (
                    <span
                      className={`rounded px-2 py-0.5 text-xs ${statusBadge(latest.status)}`}
                    >
                      {t(`home.statuses.${latest.status}`)}
                    </span>
                  )}
                  <span className="text-xs text-zinc-500">
                    {t("home.versions", { count: versions.length })}
                  </span>
                </div>

                {/* Version la plus récente en avant */}
                <div className="rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 shadow-sm p-4 space-y-2">
                  <p className="text-xs uppercase tracking-wide text-zinc-500">
                    {t("home.latest")}
                    {latest.version_label ? ` · ${latest.version_label}` : ""}
                  </p>
                  <p className="text-sm text-zinc-500">
                    {t("home.recordedOn")} {frDate(latest.recording_date)}
                  </p>
                  {(latest.key_signature || latest.capo != null || (latest.tags ?? []).length > 0) && (
                    <div className="flex gap-1 flex-wrap">
                      {latest.key_signature && (
                        <span className="rounded bg-zinc-100 px-2 py-0.5 text-xs dark:bg-zinc-800">
                          🎵 {latest.key_signature}
                        </span>
                      )}
                      {latest.capo != null && (
                        <span className="rounded bg-zinc-100 px-2 py-0.5 text-xs dark:bg-zinc-800">
                          {t("home.capo", { n: latest.capo ?? 0 })}
                        </span>
                      )}
                      {(latest.tags ?? []).map((tag) => (
                        <span
                          key={tag}
                          className="rounded bg-indigo-100 px-2 py-0.5 text-xs text-indigo-800 dark:bg-indigo-950 dark:text-indigo-200"
                        >
                          #{tag}
                        </span>
                      ))}
                    </div>
                  )}
                  <div className="flex items-center gap-4 flex-wrap">
                    {latestUrl ? (
                      <audio controls src={latestUrl} className="flex-1 min-w-0 max-w-full" preload="none" />
                    ) : (
                      <div className="h-8 flex-1 animate-pulse rounded bg-zinc-200 dark:bg-zinc-800" />
                    )}
                    <GLink
                      href={`/tracks/${latest.id}`}
                      className="text-blue-600 hover:underline text-sm whitespace-nowrap"
                    >
                      {t("home.comments")}
                    </GLink>
                  </div>
                </div>

                {/* Autres versions, repliées */}
                {versions.length > 1 && (
                  <details className="rounded-lg border bg-zinc-50 dark:bg-zinc-900/50 dark:border-zinc-800 p-3">
                    <summary className="cursor-pointer text-sm text-zinc-600 dark:text-zinc-300 select-none">
                      {t("home.prevVersions", { count: versions.length - 1 })}
                    </summary>
                    <div className="mt-3 space-y-3">
                      {versions.slice(1).map((v) => {
                        const url = urls[v.file_url];
                        return (
                          <div
                            key={v.id}
                            className="rounded border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3 space-y-2"
                          >
                            <p className="text-sm text-zinc-500">
                              {t("home.recordedOn")} {frDate(v.recording_date)}
                              {v.version_label ? ` · ${v.version_label}` : ""}
                            </p>
                            <div className="flex items-center gap-4 flex-wrap">
                              {url ? (
                                <audio controls src={url} className="flex-1 min-w-0 max-w-full" preload="none" />
                              ) : (
                                <div className="h-8 flex-1 animate-pulse rounded bg-zinc-200 dark:bg-zinc-800" />
                              )}
                              <GLink
                                href={`/tracks/${v.id}`}
                                className="text-blue-600 hover:underline text-sm whitespace-nowrap"
                              >
                                {t("home.comments")}
                              </GLink>
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  </details>
                )}
              </section>
            );
          })}
    </main>
  );
}
