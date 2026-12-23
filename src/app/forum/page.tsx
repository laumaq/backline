// Page /forum — forum communautaire (sujets publics, group_id null) + sujets
// du groupe de l'utilisateur connecté. Lecture publique pour les sujets
// communauté ; création, réponses et votes réservés aux comptes connectés
// (policies RLS dans supabase/community.sql).
"use client";

import Link from "next/link";
import { useEffect, useMemo, useState } from "react";
import { from } from "@/lib/group";
import {
  FORUM_CATEGORIES,
  categoryLabel,
  useForumMember,
  type ForumCategory,
} from "@/lib/forum";

type Topic = {
  id: string;
  title: string;
  group_id: string | null;
  category: string;
  created_at: string;
  created_by: string | null;
};

type Vote = { topic_id: string; member_id: string };

export default function ForumPage() {
  const { member, loading: memberLoading } = useForumMember();
  const [topics, setTopics] = useState<Topic[]>([]);
  const [votes, setVotes] = useState<Vote[]>([]);
  const [title, setTitle] = useState("");
  const [category, setCategory] = useState<ForumCategory>("general");
  const [visibility, setVisibility] = useState<"public" | "group">("public");
  const [filter, setFilter] = useState<string>("all");
  const [sort, setSort] = useState<"recent" | "popular">("recent");
  const [error, setError] = useState<string | null>(null);

  const load = () =>
    Promise.all([
      from("forum_topics").select("*").order("created_at", { ascending: false }),
      from("forum_votes").select("topic_id, member_id"),
    ]).then(([t, v]) => {
      if (t.error) setError(t.error.message);
      else setTopics((t.data as Topic[]) ?? []);
      if (!v.error) setVotes((v.data as Vote[]) ?? []);
    });

  useEffect(() => {
    load();
  }, []);

  const voteCount = useMemo(() => {
    const counts = new Map<string, number>();
    for (const v of votes) counts.set(v.topic_id, (counts.get(v.topic_id) ?? 0) + 1);
    return counts;
  }, [votes]);

  const myVotes = useMemo(
    () => new Set(votes.filter((v) => v.member_id === member?.id).map((v) => v.topic_id)),
    [votes, member],
  );

  const visible = useMemo(() => {
    const list = filter === "all" ? topics : topics.filter((t) => t.category === filter);
    if (sort === "popular") {
      return [...list].sort(
        (a, b) =>
          (voteCount.get(b.id) ?? 0) - (voteCount.get(a.id) ?? 0) ||
          b.created_at.localeCompare(a.created_at),
      );
    }
    return list;
  }, [topics, filter, sort, voteCount]);

  const newTopic = async () => {
    setError(null);
    if (!member || !title.trim()) return;
    const { error: err } = await from("forum_topics").insert({
      title: title.trim(),
      category,
      group_id: visibility === "group" ? member.group_id : null,
      created_by: member.id,
    });
    if (err) setError(err.message);
    else {
      setTitle("");
      setCategory("general");
      setVisibility("public");
      load();
    }
  };

  const toggleVote = async (topicId: string) => {
    setError(null);
    if (!member) return;
    if (myVotes.has(topicId)) {
      const { error: err } = await from("forum_votes")
        .delete()
        .eq("topic_id", topicId)
        .eq("member_id", member.id);
      if (err) setError(err.message);
    } else {
      const { error: err } = await from("forum_votes").insert({
        topic_id: topicId,
        member_id: member.id,
      });
      if (err) setError(err.message);
    }
    load();
  };

  const chip = (active: boolean) =>
    `rounded-full border px-3 py-1 text-xs ${
      active
        ? "border-blue-600 bg-blue-600 text-white"
        : "border-zinc-300 text-zinc-600 hover:border-zinc-500 dark:border-zinc-700 dark:text-zinc-300"
    }`;

  return (
    <main className="max-w-3xl mx-auto px-8 py-8">
      <h1 className="text-2xl font-semibold mb-1">Forum</h1>
      <p className="text-sm text-zinc-500 mb-6">
        Espace communautaire autour de Backline (open source) + sujets de ton groupe.
      </p>

      {!memberLoading && !member && (
        <p className="mb-6 rounded-xl border border-blue-200 bg-blue-50 px-4 py-3 text-sm text-blue-900 dark:border-blue-900 dark:bg-blue-950 dark:text-blue-100">
          La lecture est libre. Pour créer un sujet, voter ou répondre,{" "}
          <Link href="/login?next=/forum" className="underline">
            connecte-toi
          </Link>{" "}
          ou{" "}
          <Link href="/signup" className="underline">
            crée un compte
          </Link>
          .
        </p>
      )}

      {member && (
        <div className="mb-6 space-y-2 rounded-xl border p-4 bg-white dark:bg-zinc-950">
          <div className="flex gap-2">
            <input
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="Nouveau sujet…"
              className="flex-1 rounded border px-3 py-1.5 bg-transparent"
              onKeyDown={(e) => e.key === "Enter" && newTopic()}
            />
            <button
              onClick={newTopic}
              disabled={!title.trim()}
              className="rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700 disabled:opacity-50"
            >
              Créer
            </button>
          </div>
          <div className="flex flex-wrap gap-2 text-sm">
            <select
              value={category}
              onChange={(e) => setCategory(e.target.value as ForumCategory)}
              className="rounded border px-2 py-1 bg-transparent"
            >
              {FORUM_CATEGORIES.map((c) => (
                <option key={c.value} value={c.value}>
                  {c.label}
                </option>
              ))}
            </select>
            {member.group_id && (
              <select
                value={visibility}
                onChange={(e) => setVisibility(e.target.value as "public" | "group")}
                className="rounded border px-2 py-1 bg-transparent"
              >
                <option value="public">Communauté (public)</option>
                <option value="group">Mon groupe (privé)</option>
              </select>
            )}
            <span className="ml-auto text-xs text-zinc-400">
              Connecté en tant que {member.name}
            </span>
          </div>
        </div>
      )}

      <div className="flex flex-wrap items-center gap-2 mb-4">
        <button onClick={() => setFilter("all")} className={chip(filter === "all")}>
          Toutes
        </button>
        {FORUM_CATEGORIES.map((c) => (
          <button
            key={c.value}
            onClick={() => setFilter(c.value)}
            className={chip(filter === c.value)}
          >
            {c.label}
          </button>
        ))}
        <span className="ml-auto flex gap-2 text-xs">
          <button
            onClick={() => setSort("recent")}
            className={sort === "recent" ? "font-semibold" : "text-zinc-400"}
          >
            Récents
          </button>
          <button
            onClick={() => setSort("popular")}
            className={sort === "popular" ? "font-semibold" : "text-zinc-400"}
          >
            Populaires
          </button>
        </span>
      </div>

      {error && <p className="mb-4 text-sm text-red-600">{error}</p>}

      <ul className="rounded-xl border divide-y bg-white dark:bg-zinc-950">
        {visible.map((t) => (
          <li key={t.id} className="flex items-center gap-3 px-4 py-3">
            <button
              onClick={() => toggleVote(t.id)}
              disabled={!member}
              title={member ? "Voter pour ce sujet" : "Connecte-toi pour voter"}
              className={`flex w-12 flex-col items-center rounded border py-1 text-xs ${
                myVotes.has(t.id)
                  ? "border-blue-600 text-blue-600"
                  : "border-zinc-300 text-zinc-500 hover:border-zinc-500 dark:border-zinc-700"
              } disabled:opacity-40`}
            >
              <span>▲</span>
              <span>{voteCount.get(t.id) ?? 0}</span>
            </button>
            <Link href={`/forum/${t.id}`} className="block flex-1 hover:opacity-80">
              <span className="font-medium">{t.title}</span>
              <span className="ml-2 text-xs text-zinc-400">
                {categoryLabel(t.category)} · {t.group_id ? "groupe" : "communauté"} ·{" "}
                {new Date(t.created_at).toLocaleDateString("fr")}
              </span>
            </Link>
          </li>
        ))}
        {visible.length === 0 && (
          <li className="px-4 py-3 text-sm text-zinc-500">Aucun sujet pour l&apos;instant.</li>
        )}
      </ul>
    </main>
  );
}
