// Page /forum/[id] — détail d'un sujet et ses réponses.
"use client";

import { useEffect, useState } from "react";
import { from, groupPayload } from "@/lib/group";
import { loadIdentity, saveIdentity } from "@/lib/supabase";

type Post = { id: string; author_name: string; body: string; created_at: string };
type Topic = { id: string; title: string; group_id: string | null };

export default function TopicPage({ params }: { params: Promise<{ id: string }> }) {
  const [topic, setTopic] = useState<Topic | null>(null);
  const [posts, setPosts] = useState<Post[]>([]);
  const [body, setBody] = useState("");
  const [author, setAuthor] = useState(() => loadIdentity() || "");
  const [error, setError] = useState<string | null>(null);

  const load = () =>
    params.then(({ id }) =>
      Promise.all([
        from("forum_topics").select("id, title, group_id").eq("id", id).single(),
        from("forum_posts").select("*").eq("topic_id", id).order("created_at"),
      ]).then(([t, p]) => {
        if (t.data) setTopic(t.data);
        if (p.data) setPosts(p.data);
      }),
    );

  useEffect(() => {
    load();
  }, []);

  const send = async () => {
    setError(null);
    if (!body.trim()) return;
    const { id } = await params;
    const name = author.trim() || "Anonyme";
    saveIdentity(name);
    const { error: err } = await from("forum_posts").insert(
      groupPayload("forum_posts", {
        topic_id: id,
        author_name: name,
        body: body.trim(),
      }),
    );
    if (err) setError(err.message);
    else {
      setBody("");
      load();
    }
  };

  return (
    <main className="max-w-3xl mx-auto px-8 py-8">
      <h1 className="text-2xl font-semibold mb-4">{topic?.title ?? "…"}</h1>

      <ul className="space-y-3 mb-6">
        {posts.map((p) => (
          <li key={p.id} className="rounded-xl border p-3 bg-white dark:bg-zinc-950">
            <p className="text-sm whitespace-pre-wrap">{p.body}</p>
            <p className="mt-1 text-xs text-zinc-400">
              {p.author_name} · {new Date(p.created_at).toLocaleString("fr")}
            </p>
          </li>
        ))}
        {posts.length === 0 && <li className="text-sm text-zinc-500">Aucune réponse.</li>}
      </ul>

      <div className="flex flex-col gap-2">
        <input
          value={author}
          onChange={(e) => setAuthor(e.target.value)}
          placeholder="Ton nom (retenu localement)"
          className="rounded border px-3 py-1.5 bg-transparent"
        />
        <textarea
          value={body}
          onChange={(e) => setBody(e.target.value)}
          placeholder="Ta réponse…"
          rows={3}
          className="rounded border px-3 py-1.5 bg-transparent"
        />
        <button
          onClick={send}
          className="self-start rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
        >
          Répondre
        </button>
        {error && <p className="text-sm text-red-600">{error}</p>}
      </div>
    </main>
  );
}
