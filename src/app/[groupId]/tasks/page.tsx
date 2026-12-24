// src/app/tasks/page.tsx

"use client";

import { from, groupPayload } from "@/lib/group";
import { useEffect, useState } from "react";
import GLink from "@/components/GLink";
import { supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import { notify } from "@/lib/notify";
import { frDate, frDateTime } from "@/lib/format";
import { Member, Task, TaskStatus, Track } from "@/lib/types";

const statusKey = (s: TaskStatus) =>
  s === "todo" ? "todo" : s === "in_progress" ? "inProgress" : "done";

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
  const { t } = useI18n();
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
    from("tasks")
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
    from("members").select("id, name").then(({ data }) => {
      if (data) setMembers(data as Member[]);
    });
    from("tracks")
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
    const { error: err } = await from("tasks").insert(groupPayload("tasks", {
      title: title.trim(),
      description: description.trim() || null,
      assignee_id: assigneeId || null,
      track_id: trackId || null,
      due_date: dueDate || null,
      status: "todo",
    }));
    setBusy(false);
    if (err) {
      setError(err.message);
      return;
    }
    notify(
      "task",
      `${t("tasks.newTaskPrefix")} ${title.trim()}`,
      description.trim().slice(0, 140) || null,
      "/tasks",
      assigneeId ? [assigneeId] : undefined
    ).catch(() => {});
    setTitle("");
    setDescription("");
    setAssigneeId("");
    setTrackId("");
    setDueDate("");
    load();
  };

  const cycleStatus = async (t: Task) => {
    const next = NEXT_STATUS[t.status];
    await from("tasks")
      .update({ status: next, updated_at: new Date().toISOString() })
      .eq("id", t.id);
    load();
  };

  const remove = async (id: string) => {
    await from("tasks").delete().eq("id", id);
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
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-6">
      <h1 className="text-3xl font-bold">{t("tasks.title")}</h1>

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
            {s === "all" ? t("tasks.all") : `${t(`tasks.${statusKey(s)}`)} (${counts[s]})`}
          </button>
        ))}
        <select
          value={assigneeFilter}
          onChange={(e) => setAssigneeFilter(e.target.value)}
          className="rounded border p-1.5 bg-white dark:bg-zinc-900 dark:border-zinc-700"
          title={t("tasks.filterAssignee")}
        >
          <option value="all">{t("tasks.allMembers")}</option>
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
          placeholder={t("tasks.newTask")}
          className="w-full rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
          onKeyDown={(e) => e.key === "Enter" && create()}
        />
        <textarea
          value={description}
          onChange={(e) => setDescription(e.target.value)}
          placeholder={t("tasks.desc")}
          className="w-full rounded border p-2 text-sm dark:bg-zinc-900 dark:border-zinc-700"
          rows={2}
        />
        <div className="grid grid-cols-2 md:grid-cols-3 gap-2">
          <select
            value={assigneeId}
            onChange={(e) => setAssigneeId(e.target.value)}
            className="rounded border p-2 bg-white dark:bg-zinc-900 dark:border-zinc-700"
          >
            <option value="">{t("tasks.unassigned")}</option>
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
            <option value=""> {t("tasks.noTrack")}</option>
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
            title={t("tasks.due")}
          />
        </div>
        <button
          onClick={create}
          disabled={busy || !title.trim()}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          {t("common.add")}
        </button>
      </div>

      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">{t("common.loading")}</p>}

      <ul className="space-y-2">
        {visible.map((tk) => (
          <li
            key={tk.id}
            className={`flex items-start gap-3 rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3 ${
              tk.status === "done" ? "opacity-60" : ""
            }`}
          >
            <button
              onClick={() => cycleStatus(tk)}
              title={t("tasks.nextStatus", { status: t(`tasks.${statusKey(NEXT_STATUS[tk.status])}`) })}
              className={`mt-0.5 h-5 w-5 shrink-0 rounded-full border ${
                tk.status === "done"
                  ? "bg-emerald-500 border-emerald-500"
                  : tk.status === "in_progress"
                    ? "bg-amber-400 border-amber-400"
                    : "border-zinc-400"
              }`}
            />
            <div className="flex-1">
              <div className="flex items-center gap-2 flex-wrap">
                <span
                  className={`font-medium ${tk.status === "done" ? "line-through" : ""}`}
                >
                  {tk.title}
                </span>
                <span
                  className={`rounded px-2 py-0.5 text-xs ${STATUS_BADGES[tk.status]}`}
                >
                  {t(`tasks.${statusKey(tk.status)}`)}
                </span>
              </div>
              {tk.description && (
                <p className="text-sm text-zinc-500 mt-0.5">{tk.description}</p>
              )}
              <p className="text-xs text-zinc-500 mt-1">
                {tk.assignee?.name ? `👤 ${tk.assignee.name}` : t("tasks.unassigned")}
                {tk.track?.title ? (
                  <>
                    {" · "}
                    <GLink
                      href={tk.track_id ? `/tracks/${tk.track_id}` : "#"}
                      className="text-blue-600 hover:underline"
                    >
                      {tk.track.title}
                    </GLink>
                  </>
                ) : null}
                {tk.due_date ? ` · 📅 ${frDate(tk.due_date)}` : ""}
                {" · "}{t("tasks.createdOn")}{" "}
                {frDateTime(tk.created_at)}
              </p>
            </div>
            <button
              onClick={() => remove(tk.id)}
              className="rounded border px-2 text-xs text-red-600 dark:border-zinc-700"
              title={t("common.delete")}
            >
              ✕
            </button>
          </li>
        ))}
        {!loading && visible.length === 0 && (
          <p className="text-sm text-zinc-500">{t("tasks.noTasks")}</p>
        )}
      </ul>
    </main>
  );
}
