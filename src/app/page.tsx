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

      {Object.entries(byTitle).map(([title, versions]) => (
        <section key={title} className="space-y-3">
          <h2 className="text-xl font-semibold">{title}</h2>
          <div className="space-y-2">
            {versions.map((v) => (
              <div
                key={v.id}
                className="flex items-center gap-4 rounded-lg border p-4 bg-white shadow-sm"
              >
                <div className="flex-1">
                  <p className="text-sm text-zinc-500">
                    Enregistré le{" "}
                    {new Date(v.recording_date).toLocaleDateString("fr-BE")}
                  </p>
                  <a
                    href={`/tracks/${v.id}`}
                    className="text-blue-600 hover:underline text-sm"
                  >
                    Ouvrir les commentaires →
                  </a>
                </div>
                <audio controls src={trackUrl(v.file_url)} className="w-72" />
              </div>
            ))}
          </div>
        </section>
      ))}

      {tracks.length === 0 && (
        <p>Aucun morceau pour l&apos;instant. Uploade ta première version !</p>
      )}
    </main>
  );
}