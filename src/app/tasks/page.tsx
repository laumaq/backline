// src/app/tasks/page.tsx

"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { frDate, frDateTime } from "@/lib/format";
import { Member, Task, TaskStatus, Track } from "@/lib/types";

const STATUS_LABELS: Record<TaskStatus, string> = {
  todo: "À faire",
  in_progress: "En cours",
  done: "Fait",
};

const STATUS_BADGES: Record<TaskStatus, string> = {
  todo: "bg-zinc-200 text-zinc-700",
  in_progress: "bg-amber-100 text-amber-800",
  done: "bg-emerald-100 text-emerald-800",
};

const NEXT_STATUS: Record<TaskStatus, TaskStatus> = {
  todo: "in_progress",
  in_progress: "done",
  done: "todo",
};

export default function TasksPage() {
  const [tasks, setTasks] = useState<Task[]>([]);
  const [members, setMembers] = useState<Member[]>([]);
  const [tracks, setTracks] = useState<Pick<Track, "id" | "title">[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [statusFilter, setStatusFilter] = useState<"all" | TaskStatus>("all");
  const [assigneeFilter, setAssigneeFilter] = useState<string>("all");

  // formulaire
  const [title, setTitle] = useState("");
  const [description, setDescription] = useState("");
  const [assigneeId, setAssigneeId] = useState("");
  const [trackId, setTrackId] = useState("");
  const [dueDate, setDueDate] = useState("");
  const [busy, setBusy] = useState(false);

  const load = () =>
    supabase
      .from("tasks")
      .select(
        `*, assignee:members!tasks_assignee_id_fkey(name), track:tracks!tasks_track_id_fkey(title)`
      )
      .order("status", { ascending: true })
      .order("due_date", { ascending: true, nullsFirst: false })
      .order("created_at", { ascending: false })
      .then(({ data, error }) => {
        if (error) setError(error.message);
        else setTasks((data as unknown as Task[]) || []);
        setLoading(false);
      });

  useEffect(() => {
    load();
    supabase.from("members").select("id, name").then(({ data }) => {
      if (data) setMembers(data as Member[]);
    });
    supabase
      .from("tracks")
      .select("id, title")
      .order("title")
      .then(({ data }) => {
        if (data) setTracks(data as Pick<Track, "id" | "title">[]);
      });
    const channel = supabase
      .channel("tasks")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "tasks" },
        () => load()
      )
      .subscribe();
    return () => {
      supabase.removeChannel(channel);
    };
     
  }, []);

  const create = async () => {
    if (!title.trim() || busy) return;
    setBusy(true);
    setError(null);
    const { error: err } = await supabase.from("tasks").insert({
      title: title.trim(),
      description: description.trim() || null,
      assignee_id: assigneeId || null,
      track_id: trackId || null,
      due_date: dueDate || null,
      status: "todo",
    });
    setBusy(false);
    if (err) {
      setError(err.message);
      return;
    }
    setTitle("");
    setDescription("");
    setAssigneeId("");
    setTrackId("");
    setDueDate("");
    load();
  };

  const cycleStatus = async (t: Task) => {
    const next = NEXT_STATUS[t.status];
    await supabase
      .from("tasks")
      .update({ status: next, updated_at: new Date().toISOString() })
      .eq("id", t.id);
    load();
  };

  const remove = async (id: string) => {
    await supabase.from("tasks").delete().eq("id", id);
    load();
  };

  const visible = tasks.filter(
    (t) =>
      (statusFilter === "all" || t.status === statusFilter) &&
      (assigneeFilter === "all" || t.assignee_id === assigneeFilter)
  );
  const counts = {
    todo: tasks.filter((t) => t.status === "todo").length,
    in_progress: tasks.filter((t) => t.status === "in_progress").length,
    done: tasks.filter((t) => t.status === "done").length,
  };

  return (
    <main className="max-w-3xl mx-auto p-8 space-y-6">
      <h1 className="text-3xl font-bold">Tâches</h1>

      <div className="flex gap-2 flex-wrap text-sm">
        {(["all", "todo", "in_progress", "done"] as const).map((s) => (
          <button
            key={s}
            onClick={() => setStatusFilter(s)}
            className={`rounded-full border px-3 py-1 ${
              statusFilter === s
                ? "bg-blue-600 text-white border-blue-600"
                : "dark:border-zinc-700"
            }`}
          >
            {s === "all" ? "Toutes" : `${STATUS_LABELS[s]} (${counts[s]})`}
          </button>
        ))}
        <select
          value={assigneeFilter}
          onChange={(e) => setAssigneeFilter(e.target.value)}
          className="rounded border p-1.5 bg-white dark:bg-zinc-900 dark:border-zinc-700"
          title="Filtrer par assigné"
        >
          <option value="all">Tous les membres</option>
          {members.map((m) => (
            <option key={m.id} value={m.id}>
              {m.name}
            </option>
          ))}
        </select>
      </div>

      <div className="rounded-lg border p-4 space-y-3 dark:border-zinc-800">
        <input
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          placeholder="Nouvelle tâche (ex. mixer la v3 de Corbo-rageux)"
          className="w-full rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
          onKeyDown={(e) => e.key === "Enter" && create()}
        />
        <textarea
          value={description}
          onChange={(e) => setDescription(e.target.value)}
          placeholder="Description (optionnel)"
          className="w-full rounded border p-2 text-sm dark:bg-zinc-900 dark:border-zinc-700"
          rows={2}
        />
        <div className="grid grid-cols-2 md:grid-cols-3 gap-2">
          <select
            value={assigneeId}
            onChange={(e) => setAssigneeId(e.target.value)}
            className="rounded border p-2 bg-white dark:bg-zinc-900 dark:border-zinc-700"
          >
            <option value="">Non assigné</option>
            {members.map((m) => (
              <option key={m.id} value={m.id}>
                {m.name}
              </option>
            ))}
          </select>
          <select
            value={trackId}
            onChange={(e) => setTrackId(e.target.value)}
            className="rounded border p-2 bg-white dark:bg-zinc-900 dark:border-zinc-700"
          >
            <option value="">Aucun morceau</option>
            {tracks.map((t) => (
              <option key={t.id} value={t.id}>
                {t.title}
              </option>
            ))}
          </select>
          <input
            type="date"
            value={dueDate}
            onChange={(e) => setDueDate(e.target.value)}
            className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            title="Échéance"
          />
        </div>
        <button
          onClick={create}
          disabled={busy || !title.trim()}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          Ajouter
        </button>
      </div>

      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">Chargement…</p>}

      <ul className="space-y-2">
        {visible.map((t) => (
          <li
            key={t.id}
            className={`flex items-start gap-3 rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3 ${
              t.status === "done" ? "opacity-60" : ""
            }`}
          >
            <button
              onClick={() => cycleStatus(t)}
              title={`Passer à : ${STATUS_LABELS[NEXT_STATUS[t.status]]}`}
              className={`mt-0.5 h-5 w-5 shrink-0 rounded-full border ${
                t.status === "done"
                  ? "bg-emerald-500 border-emerald-500"
                  : t.status === "in_progress"
                    ? "bg-amber-400 border-amber-400"
                    : "border-zinc-400"
              }`}
            />
            <div className="flex-1">
              <div className="flex items-center gap-2 flex-wrap">
                <span
                  className={`font-medium ${t.status === "done" ? "line-through" : ""}`}
                >
                  {t.title}
                </span>
                <span
                  className={`rounded px-2 py-0.5 text-xs ${STATUS_BADGES[t.status]}`}
                >
                  {STATUS_LABELS[t.status]}
                </span>
              </div>
              {t.description && (
                <p className="text-sm text-zinc-500 mt-0.5">{t.description}</p>
              )}
              <p className="text-xs text-zinc-500 mt-1">
                {t.assignee?.name ? `👤 ${t.assignee.name}` : "Non assigné"}
                {t.track?.title ? (
                  <>
                    {" · "}
                    <Link
                      href={t.track_id ? `/tracks/${t.track_id}` : "#"}
                      className="text-blue-600 hover:underline"
                    >
                      {t.track.title}
                    </Link>
                  </>
                ) : null}
                {t.due_date ? ` · 📅 ${frDate(t.due_date)}` : ""}
                {" · créé le "}
                {frDateTime(t.created_at)}
              </p>
            </div>
            <button
              onClick={() => remove(t.id)}
              className="rounded border px-2 text-xs text-red-600 dark:border-zinc-700"
              title="Supprimer"
            >
              ✕
            </button>
          </li>
        ))}
        {!loading && visible.length === 0 && (
          <p className="text-sm text-zinc-500">Aucune tâche ici.</p>
        )}
      </ul>
    </main>
  );
}
