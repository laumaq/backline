// Page /forum/[id] — détail d'un sujet et ses réponses. Lecture publique
// pour les sujets communauté ; répondre et voter exigent un compte connecté.
"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import { from } from "@/lib/group";
import { categoryLabel, useForumMember } from "@/lib/forum";

type Post = {
  id: string;
  author_name: string;
  body: string;
  created_at: string;
};
type Topic = {
  id: string;
  title: string;
  group_id: string | null;
  category: string;
  created_at: string;
};

export default function TopicPage({ params }: { params: Promise<{ id: string }> }) {
  const { member, loading: memberLoading } = useForumMember();
  const [topic, setTopic] = useState<Topic | null>(null);
  const [posts, setPosts] = useState<Post[]>([]);
  const [voteCount, setVoteCount] = useState(0);
  const [voted, setVoted] = useState(false);
  const [body, setBody] = useState("");
  const [topicId, setTopicId] = useState("");
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(
    () =>
      params.then(({ id }) => {
        setTopicId(id);
        return Promise.all([
          from("forum_topics").select("id, title, group_id, category, created_at").eq("id", id).single(),
          from("forum_posts").select("*").eq("topic_id", id).order("created_at"),
          from("forum_votes").select("member_id").eq("topic_id", id),
        ]).then(([t, p, v]) => {
          if (t.data) setTopic(t.data as Topic);
          if (p.data) setPosts((p.data as Post[]) ?? []);
          const rows = (v.data as { member_id: string }[]) ?? [];
          setVoteCount(rows.length);
          setVoted(!!member && rows.some((r) => r.member_id === member.id));
        });
      }),
    [params, member],
  );

  useEffect(() => {
    load();
  }, [load]);

  const send = async () => {
    setError(null);
    if (!member || !body.trim()) return;
    const { id } = await params;
    const { error: err } = await from("forum_posts").insert({
      topic_id: id,
      group_id: topic?.group_id ?? null,
      author_id: member.id,
      author_name: member.name,
      body: body.trim(),
    });
    if (err) setError(err.message);
    else {
      setBody("");
      load();
    }
  };

  const toggleVote = async () => {
    setError(null);
    if (!member || !topic) return;
    if (voted) {
      const { error: err } = await from("forum_votes")
        .delete()
        .eq("topic_id", topic.id)
        .eq("member_id", member.id);
      if (err) setError(err.message);
    } else {
      const { error: err } = await from("forum_votes").insert({
        topic_id: topic.id,
        member_id: member.id,
      });
      if (err) setError(err.message);
    }
    load();
  };

  return (
    <main className="max-w-3xl mx-auto px-8 py-8">
      <div className="flex items-start gap-3 mb-4">
        <button
          onClick={toggleVote}
          disabled={!member}
          title={member ? "Voter pour ce sujet" : "Connecte-toi pour voter"}
          className={`flex w-12 flex-col items-center rounded border py-1 text-xs ${
            voted
              ? "border-blue-600 text-blue-600"
              : "border-zinc-300 text-zinc-500 hover:border-zinc-500 dark:border-zinc-700"
          } disabled:opacity-40`}
        >
          <span>▲</span>
          <span>{voteCount}</span>
        </button>
        <div>
          <h1 className="text-2xl font-semibold">{topic?.title ?? "…"}</h1>
          {topic && (
            <p className="text-xs text-zinc-400">
              {categoryLabel(topic.category)} · {topic.group_id ? "groupe" : "communauté"} ·{" "}
              {new Date(topic.created_at).toLocaleDateString("fr")}
            </p>
          )}
        </div>
      </div>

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

      {member ? (
        <div className="flex flex-col gap-2">
          <textarea
            value={body}
            onChange={(e) => setBody(e.target.value)}
            placeholder="Ta réponse…"
            rows={3}
            className="rounded border px-3 py-1.5 bg-transparent"
          />
          <button
            onClick={send}
            disabled={!body.trim()}
            className="self-start rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700 disabled:opacity-50"
          >
            Répondre
          </button>
        </div>
      ) : (
        !memberLoading && (
          <p className="text-sm text-zinc-500">
            Pour répondre,{" "}
            <Link href={`/login?next=/forum/${topicId}`} className="underline">
              connecte-toi
            </Link>
            .
          </p>
        )
      )}
      {error && <p className="mt-2 text-sm text-red-600">{error}</p>}
    </main>
  );
}
