// \src\app\page.tsx

"use client";

import { useEffect, useState } from "react";
import { supabase, trackUrl } from "@/lib/supabase";

type Track = {
  id: string;
  title: string;
  recording_date: string;
  file_url: string;
};

export default function Home() {
  const [tracks, setTracks] = useState<Track[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    supabase
      .from("tracks")
      .select("*")
      .order("recording_date", { ascending: false })
      .then(({ data, error }) => {
        if (error) setError(error.message);
        else setTracks(data || []);
        setLoading(false);
      });
  }, []);

  // Regroupe les versions par titre de morceau
  const byTitle = tracks.reduce<Record<string, Track[]>>((acc, t) => {
    (acc[t.title] ||= []).push(t);
    return acc;
  }, {});

  // Trie les versions de chaque morceau par date décroissante
  Object.values(byTitle).forEach((versions) => {
    versions.sort(
      (a, b) =>
        new Date(b.recording_date).getTime() -
        new Date(a.recording_date).getTime()
    );
  });

  if (loading) return <p className="p-8">Chargement…</p>;
  if (error) return <p className="p-8 text-red-600">Erreur : {error}</p>;

  return (
    <main className="max-w-3xl mx-auto p-8 space-y-10">
      <h1 className="text-3xl font-bold">Black Sun Act — Portail</h1>

      <a
        href="/upload"
        className="inline-block rounded bg-blue-600 px-4 py-2 text-white"
      >
        + Nouvelle version
      </a>

      {Object.entries(byTitle).map(([title, versions]) => {
        const latest = versions[0];
        return (
          <section key={title} className="space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="text-xl font-semibold">{title}</h2>
              <span className="text-xs text-zinc-500">
                {versions.length} version{versions.length > 1 ? "s" : ""}
              </span>
            </div>

            {/* Version la plus récente en avant */}
            <div className="rounded-lg border bg-white shadow-sm p-4 space-y-2">
              <p className="text-xs uppercase tracking-wide text-zinc-500">
                Dernière version
              </p>
              <p className="text-sm text-zinc-500">
                Enregistré le{" "}
                {new Date(latest.recording_date).toLocaleDateString("fr-BE")}
              </p>
              <div className="flex items-center gap-4">
                <audio
                  controls
                  src={trackUrl(latest.file_url)}
                  className="flex-1"
                />
                <a
                  href={`/tracks/${latest.id}`}
                  className="text-blue-600 hover:underline text-sm whitespace-nowrap"
                >
                  Commentaires →
                </a>
              </div>
            </div>

            {/* Autres versions, repliées */}
            {versions.length > 1 && (
              <details className="rounded-lg border bg-zinc-50 p-3">
                <summary className="cursor-pointer text-sm text-zinc-600 select-none">
                  Voir les {versions.length - 1} version
                  {versions.length - 1 > 1 ? "s" : ""} précédente
                  {versions.length - 1 > 1 ? "s" : ""}
                </summary>
                <div className="mt-3 space-y-3">
                  {versions.slice(1).map((v) => (
                    <div
                      key={v.id}
                      className="rounded border bg-white p-3 space-y-2"
                    >
                      <p className="text-sm text-zinc-500">
                        Enregistré le{" "}
                        {new Date(v.recording_date).toLocaleDateString(
                          "fr-BE"
                        )}
                      </p>
                      <div className="flex items-center gap-4">
                        <audio
                          controls
                          src={trackUrl(v.file_url)}
                          className="flex-1"
                        />
                        <a
                          href={`/tracks/${v.id}`}
                          className="text-blue-600 hover:underline text-sm whitespace-nowrap"
                        >
                          Commentaires →
                        </a>
                      </div>
                    </div>
                  ))}
                </div>
              </details>
            )}
          </section>
        );
      })}

      {tracks.length === 0 && (
        <p>Aucun morceau pour l&apos;instant. Uploade ta première version !</p>
      )}
    </main>
  );
}