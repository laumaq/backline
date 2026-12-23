// Page /forum — forum communautaire (topics publics, group_id null) + topics
// du groupe. Lisible par tous (anon), création de topic/post ouverte.
"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { from, groupPayload, getGroupId } from "@/lib/group";

type Topic = {
  id: string;
  title: string;
  group_id: string | null;
  created_at: string;
  created_by: string | null;
};

export default function ForumPage() {
  const [topics, setTopics] = useState<Topic[]>([]);
  const [title, setTitle] = useState("");
  const [error, setError] = useState<string | null>(null);

  const load = () =>
    from("forum_topics")
      .select("*")
      .or(`group_id.is.null,group_id.eq.${getGroupId()}`)
      .order("created_at", { ascending: false })
      .then(({ data, error: err }) => {
        if (err) setError(err.message);
        else setTopics(data ?? []);
      });

  useEffect(() => {
    load();
  }, []);

  const newTopic = async () => {
    setError(null);
    if (!title.trim()) return;
    const { error: err } = await from("forum_topics").insert(
      groupPayload("forum_topics", { title: title.trim(), created_by: null }),
    );
    if (err) setError(err.message);
    else {
      setTitle("");
      load();
    }
  };

  return (
    <main className="max-w-3xl mx-auto px-8 py-8">
      <h1 className="text-2xl font-semibold mb-1">Forum</h1>
      <p className="text-sm text-zinc-500 mb-6">
        Espace communautaire autour de Backline (open source) + sujets de ton groupe.
      </p>

      <div className="flex gap-2 mb-6">
        <input
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          placeholder="Nouveau sujet…"
          className="flex-1 rounded border px-3 py-1.5 bg-transparent"
          onKeyDown={(e) => e.key === "Enter" && newTopic()}
        />
        <button
          onClick={newTopic}
          className="rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
        >
          Créer
        </button>
      </div>
      {error && <p className="mb-4 text-sm text-red-600">{error}</p>}

      <ul className="rounded-xl border divide-y bg-white dark:bg-zinc-950">
        {topics.map((t) => (
          <li key={t.id}>
            <Link href={`/forum/${t.id}`} className="block px-4 py-3 hover:bg-zinc-50 dark:hover:bg-zinc-900">
              <span className="font-medium">{t.title}</span>
              <span className="ml-2 text-xs text-zinc-400">
                {t.group_id ? "groupe" : "communauté"} · {new Date(t.created_at).toLocaleDateString("fr")}
              </span>
            </Link>
          </li>
        ))}
        {topics.length === 0 && (
          <li className="px-4 py-3 text-sm text-zinc-500">Aucun sujet pour l&apos;instant.</li>
        )}
      </ul>
    </main>
  );
}
