// src/app/planning/page.tsx — agenda du groupe en mode liste :
// boutons « + Répétition » (récurrence), « + Concert », « + Événement » ;
// présence : tous les membres présents par défaut, chacun signale son absence.

"use client";

import { from, groupPayload } from "@/lib/group";
import { useEffect, useState } from "react";
import GLink from "@/components/GLink";
import { loadIdentity, supabase } from "@/lib/supabase";
import { buildIcs } from "@/lib/ics";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import { notify } from "@/lib/notify";
import { myChoice, tallyVotes } from "@/lib/polls";
import { expandRecurrence, type RecurrenceRule } from "@/lib/recurrence";
import {
  Attendee,
  AvailabilityPoll,
  Event,
  EventKind,
  EVENT_KIND_LABELS,
  Rehearsal,
  Setlist,
} from "@/lib/types";

const fmtWhen = (iso: string) => {
  const d = new Date(iso);
  return d.toLocaleString("fr-BE", {
    weekday: "short",
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
};

const downloadIcs = (
  uid: string,
  summary: string,
  startsAt: string,
  place: string | null,
  notes: string | null
) => {
  const ics = buildIcs({
    uid,
    summary,
    startsAt: new Date(startsAt),
    durationMinutes: 180,
    place,
    description: notes,
  });
  const blob = new Blob([ics], { type: "text/calendar;charset=utf-8" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = `${summary.replace(/[^\w-]+/g, "-")}.ics`;
  a.click();
  URL.revokeObjectURL(a.href);
};

type AgendaItem = {
  id: string;
  kind: EventKind;
  title: string;
  starts_at: string;
  place: string | null;
  notes: string | null;
  setlist_id: string | null;
  setlistName: string | null;
  seriesId: string | null;
  recurrence: string | null;
  attendees: Attendee[];
  polls: AvailabilityPoll[];
  isEvent: boolean;
};

export default function PlanningPage() {
  const { t } = useI18n();
  const { gpath: gp } = useGroup();
  const [rehearsals, setRehearsals] = useState<Rehearsal[]>([]);
  const [events, setEvents] = useState<Event[]>([]);
  const [setlists, setSetlists] = useState<Setlist[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [showPast, setShowPast] = useState(false);

  // formulaire
  const [formMode, setFormMode] = useState<"rehearsal" | "concert" | "event">(
    "rehearsal"
  );
  const [title, setTitle] = useState("");
  const [when, setWhen] = useState("");
  const [place, setPlace] = useState("");
  const [notes, setNotes] = useState("");
  const [evSetlistId, setEvSetlistId] = useState("");
  const [evKind, setEvKind] = useState<EventKind>("jam");
  const [recurrence, setRecurrence] = useState<RecurrenceRule>("none");
  const [endMode, setEndMode] = useState<"count" | "until" | "forever">("count");
  const [recCount, setRecCount] = useState("8");
  const [recUntil, setRecUntil] = useState("");

  const load = () => {
    setLoading(true);
    Promise.all([
      from("rehearsals")
        .select(
          "*, attendees:rehearsal_attendees(member_id, status, member:members!rehearsal_attendees_member_id_fkey(name)), polls:availability_polls(*, votes:poll_votes(member_id, choice, member:members!poll_votes_member_id_fkey(name)))"
        )
        .order("starts_at", { ascending: true }),
      from("events")
        .select(
          `*, setlist:setlists!events_setlist_id_fkey(name), attendees:event_attendees(member_id, status, member:members!event_attendees_member_id_fkey(name)), polls:availability_polls(*, votes:poll_votes(member_id, choice, member:members!poll_votes_member_id_fkey(name)))`
        )
        .order("starts_at", { ascending: true }),
      from("setlists").select("id, name").order("name"),
    ])
      .then(([r, e, s]) => {
        setRehearsals((r.data ?? []) as Rehearsal[]);
        setEvents((e.data ?? []) as Event[]);
        setSetlists((s.data ?? []) as Setlist[]);
        setLoading(false);
      })
      .catch((err) => {
        setError(String(err));
        setLoading(false);
      });
  };

  useEffect(() => {
    queueMicrotask(load);
    const ch1 = supabase
      .channel("rehearsals")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "rehearsals" },
        () => load()
      )
      .subscribe();
    const ch2 = supabase
      .channel("events")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "events" },
        () => load()
      )
      .subscribe();
    const ch3 = supabase
      .channel("availability_polls")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "availability_polls" },
        () => load()
      )
      .subscribe();
    const ch4 = supabase
      .channel("poll_votes")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "poll_votes" },
        () => load()
      )
      .subscribe();
    return () => {
      supabase.removeChannel(ch1);
      supabase.removeChannel(ch2);
      supabase.removeChannel(ch3);
      supabase.removeChannel(ch4);
    };
  }, []);

  const toIso = (local: string) => new Date(local).toISOString();

  const add = async () => {
    if (!when || busy) return;
    setBusy(true);
    setError(null);
    try {
      if (formMode === "rehearsal") {
        const startsAt = new Date(toIso(when));
        const head = await from("rehearsals")
          .insert({
            title: title.trim() || null,
            starts_at: toIso(when),
            place: place.trim() || null,
            notes: notes.trim() || null,
            kind: "rehearsal",
            recurrence,
            recurrence_until:
              endMode === "until" && recUntil
                ? new Date(recUntil).toISOString().slice(0, 10)
                : null,
            recurrence_count:
              endMode === "count" ? parseInt(recCount) || null : null,
          })
          .select("id")
          .single();
        if (recurrence !== "none") {
          const dates = expandRecurrence(
            startsAt,
            recurrence,
            endMode === "until" && recUntil ? new Date(recUntil) : null,
            endMode === "count" ? parseInt(recCount) || null : null
          );
          for (const d of dates.slice(1)) {
            await from("rehearsals").insert(groupPayload("rehearsals", {
              title: title.trim() || null,
              starts_at: d.toISOString(),
              place: place.trim() || null,
              notes: notes.trim() || null,
              kind: "rehearsal",
              series_id: (head.data as { id: string }).id,
            }));
          }
        }
      } else {
        await from("events").insert(groupPayload("events", {
          name: title.trim(),
          starts_at: toIso(when),
          place: place.trim() || null,
          setlist_id: evSetlistId || null,
          notes: notes.trim() || null,
          kind: formMode === "concert" ? "concert" : evKind,
        }));
      }
      const label =
        formMode === "rehearsal" ? title.trim() || "Répétition" : title.trim();
      notify(
        "event",
        `${formMode === "rehearsal" ? "Répétition" : "Événement"} : ${label}`,
        `${fmtWhen(toIso(when))}${place.trim() ? ` · ${place.trim()}` : ""}`,
        "/planning"
      ).catch(() => {});
      setTitle("");
      setWhen("");
      setPlace("");
      setNotes("");
      setEvSetlistId("");
      setRecurrence("none");
      load();
    } catch (err) {
      setError(String(err));
    } finally {
      setBusy(false);
    }
  };

  const setMyAttendance = async (
    isEvent: boolean,
    id: string,
    status: "yes" | "no" | "maybe"
  ) => {
    const me = loadIdentity();
    if (!me) return;
    const table = isEvent ? "event_attendees" : "rehearsal_attendees";
    const fk = isEvent ? "event_id" : "rehearsal_id";
    await from(table).upsert(
      { [fk]: id, member_id: me, status },
      { onConflict: `${fk},member_id` }
    );
    load();
  };

  // ------------------------------------------------------------- sondages
  const [pollDrafts, setPollDrafts] = useState<Record<string, string>>({});
  const [addingPollFor, setAddingPollFor] = useState<string | null>(null);

  const itemKey = (i: AgendaItem) => `${i.isEvent ? "e" : "r"}-${i.id}`;

  const createPoll = async (item: AgendaItem, question: string) => {
    const me = loadIdentity();
    const q = question.trim();
    if (!q) return;
    await from("availability_polls").insert(groupPayload("availability_polls", {
      rehearsal_id: item.isEvent ? null : item.id,
      event_id: item.isEvent ? item.id : null,
      question: q,
      created_by: me,
    }));
    notify(
      "poll",
      `Sondage : ${q}`,
      `Sur « ${item.title} » (${fmtWhen(item.starts_at)})`,
      "/planning"
    ).catch(() => {});
    setPollDrafts((d) => ({ ...d, [itemKey(item)]: "" }));
    setAddingPollFor(null);
    load();
  };

  const vote = async (poll: AvailabilityPoll, choice: "yes" | "no" | "maybe") => {
    const me = loadIdentity();
    if (!me) return;
    await from("poll_votes").upsert(
      { poll_id: poll.id, member_id: me, choice },
      { onConflict: "poll_id,member_id" }
    );
    load();
  };

  const deletePoll = async (poll: AvailabilityPoll) => {
    if (!window.confirm(t("planning.deletePollConfirm"))) return;
    await from("availability_polls").delete().eq("id", poll.id);
    load();
  };

  const deleteItem = async (item: AgendaItem) => {
    const isSeries =
      !item.isEvent &&
      (item.seriesId !== null ||
        (item.recurrence !== null && item.recurrence !== "none"));
    const wholeSeries =
      isSeries &&
      window.confirm(
        t("planning.deleteSeriesConfirm")
      );
    if (item.isEvent) {
      await from("events").delete().eq("id", item.id);
    } else if (wholeSeries) {
      // Depuis une occurrence, cibler la tête de série (series_id).
      const headId = item.seriesId ?? item.id;
      await from("rehearsals")
        .delete()
        .or(`id.eq.${headId},series_id.eq.${headId}`);
    } else {
      await from("rehearsals").delete().eq("id", item.id);
    }
    load();
  };

  const items: AgendaItem[] = [
    ...rehearsals.map((r) => ({
      id: r.id,
      kind: r.kind,
      title: r.title ?? "Répétition",
      starts_at: r.starts_at,
      place: r.place,
      notes: r.notes,
      setlist_id: null,
      setlistName: null,
      seriesId: r.series_id ?? null,
      recurrence: r.recurrence ?? null,
      attendees: r.attendees ?? [],
      polls: (r.polls ?? []) as AvailabilityPoll[],
      isEvent: false,
    })),
    ...events.map((e) => ({
      id: e.id,
      kind: e.kind,
      title: e.name,
      starts_at: e.starts_at,
      place: e.place,
      notes: e.notes,
      setlist_id: e.setlist_id,
      setlistName: e.setlist?.name ?? null,
      seriesId: null,
      recurrence: null,
      attendees: e.attendees ?? [],
      polls: (e.polls ?? []) as AvailabilityPoll[],
      isEvent: true,
    })),
  ].sort((a, b) => new Date(a.starts_at).getTime() - new Date(b.starts_at).getTime());

  const [now] = useState(() => Date.now() - 24 * 3600 * 1000);
  const upcoming = items.filter((i) => new Date(i.starts_at).getTime() >= now);
  const past = items.filter((i) => new Date(i.starts_at).getTime() < now);

  const attendanceLine = (item: AgendaItem) => {
    const a = item.attendees;
    const me = loadIdentity();
    const my = a.find((x) => x.member_id === me)?.status ?? "yes";
    // Par défaut tout le monde est présent.
    const summary =
      a.length === 0
        ? t("planning.allPresent")
        : t("planning.attendanceSummary", {
            yes: a.filter((x) => x.status === "yes").length,
            maybe: a.filter((x) => x.status === "maybe").length,
            no: a.filter((x) => x.status === "no").length,
          });
    return (
      <div className="mt-1 flex items-center gap-2 text-xs text-zinc-500">
        <span>{t("planning.attendance")}{summary}</span>
        <span className="ml-auto flex gap-1">
          {(["yes", "maybe", "no"] as const).map((st) => (
            <button
              key={st}
              onClick={() => setMyAttendance(item.isEvent, item.id, st)}
              className={`rounded border px-1.5 py-0.5 ${my === st ? "border-blue-600 text-blue-600" : "dark:border-zinc-700"}`}
              title={st === "yes" ? t("planning.present") : st === "maybe" ? t("planning.maybe") : t("planning.absent")}
            >
              {st === "yes" ? "✓" : st === "maybe" ? "?" : "✗"}
            </button>
          ))}
        </span>
      </div>
    );
  };

  const pollSection = (item: AgendaItem) => {
    const me = loadIdentity();
    const key = itemKey(item);
    return (
      <div className="mt-2 border-t border-zinc-200 dark:border-zinc-800 pt-2 space-y-2">
        {item.polls.map((p) => {
          const votes = p.votes ?? [];
          const tally = tallyVotes(votes);
          const my = myChoice(votes, me);
          return (
            <div key={p.id} className="rounded bg-zinc-50 dark:bg-zinc-800/60 p-2 text-xs">
              <div className="flex items-center gap-2">
                <span className="font-medium">🗳 {p.question}</span>
                <span className="ml-auto text-zinc-500">
                  {tally.yes} ✓ · {tally.maybe} ? · {tally.no} ✗
                </span>
                <button
                  onClick={() => deletePoll(p)}
                  className="text-red-500"
                  title={t("common.delete")}
                >
                  🗑
                </button>
              </div>
              {votes.length > 0 && (
                <div className="mt-1 flex flex-wrap gap-1 text-zinc-500">
                  {votes.map((v) => (
                    <span
                      key={v.member_id}
                      className="rounded-full border border-zinc-300 dark:border-zinc-700 px-1.5 py-0.5"
                    >
                      {v.member?.name ?? "?"} {v.choice === "yes" ? "✓" : v.choice === "maybe" ? "?" : "✗"}
                    </span>
                  ))}
                </div>
              )}
              <div className="mt-1 flex gap-1">
                {(["yes", "maybe", "no"] as const).map((c) => (
                  <button
                    key={c}
                    onClick={() => vote(p, c)}
                    className={`rounded border px-1.5 py-0.5 ${my === c ? "border-blue-600 text-blue-600" : "dark:border-zinc-700"}`}
                  >
                    {c === "yes" ? "✓" : c === "maybe" ? "?" : "✗"}
                  </button>
                ))}
              </div>
            </div>
          );
        })}
        {addingPollFor === key ? (
          <div className="flex gap-1">
            <input
              autoFocus
              value={pollDrafts[key] ?? ""}
              onChange={(e) =>
                setPollDrafts((d) => ({ ...d, [key]: e.target.value }))
              }
              onKeyDown={(e) => {
                if (e.key === "Enter") createPoll(item, pollDrafts[key] ?? "");
                if (e.key === "Escape") setAddingPollFor(null);
              }}
              placeholder={t("planning.pollQuestion")}
              className="flex-1 rounded border p-1 text-xs dark:bg-zinc-900 dark:border-zinc-700"
            />
            <button
              onClick={() => createPoll(item, pollDrafts[key] ?? "")}
              disabled={!(pollDrafts[key] ?? "").trim()}
              className="rounded bg-blue-600 px-2 py-1 text-white disabled:opacity-50"
            >
              OK
            </button>
            <button
              onClick={() => setAddingPollFor(null)}
              className="rounded border px-2 py-1 dark:border-zinc-700"
            >
              ✕
            </button>
          </div>
        ) : (
          <button
            onClick={() => setAddingPollFor(key)}
            className="text-xs text-blue-600 hover:underline"
          >
            {t("planning.addPoll")}
          </button>
        )}
      </div>
    );
  };

  const inputCls =
    "rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700";

  return (
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-6">
      <h1 className="text-3xl font-bold">{t("planning.title")}</h1>
      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">{t("common.loading")}</p>}

      {/* Boutons d'ajout */}
      <div className="flex gap-2">
        {(
          [
            ["rehearsal", t("planning.addRehearsal")],
            ["concert", t("planning.addConcert")],
            ["event", t("planning.addEvent")],
          ] as const
        ).map(([mode, label]) => (
          <button
            key={mode}
            onClick={() => setFormMode(mode)}
            className={`rounded px-4 py-2 text-white ${
              formMode === mode ? "bg-blue-600" : "bg-zinc-500"
            }`}
          >
            {label}
          </button>
        ))}
      </div>

      {/* Formulaire */}
      <div className="rounded-lg border p-4 space-y-2 dark:border-zinc-800">
        <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
          <input
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder={formMode === "rehearsal" ? t("planning.titleOpt") : t("planning.name")}
            className={inputCls}
          />
          <input
            type="datetime-local"
            value={when}
            onChange={(e) => setWhen(e.target.value)}
            className={inputCls}
          />
          <input
            value={place}
            onChange={(e) => setPlace(e.target.value)}
            placeholder={t("planning.place")}
            className={inputCls}
          />
          <button
            onClick={add}
            disabled={busy || !when || (formMode !== "rehearsal" && !title.trim())}
            className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
          >
            {t("common.add")}
          </button>
        </div>
        {formMode === "rehearsal" && (
          <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
            <select
              value={recurrence}
              onChange={(e) => setRecurrence(e.target.value as RecurrenceRule)}
              className={inputCls}
            >
              <option value="none">{t("planning.recNone")}</option>
              <option value="daily">{t("planning.recDaily")}</option>
              <option value="weekly">{t("planning.recWeekly")}</option>
              <option value="monthly">{t("planning.recMonthly")}</option>
            </select>
            {recurrence !== "none" && (
              <>
                <select
                  value={endMode}
                  onChange={(e) => setEndMode(e.target.value as typeof endMode)}
                  className={inputCls}
                >
                  <option value="count">{t("planning.endCount")}</option>
                  <option value="until">{t("planning.endUntil")}</option>
                  <option value="forever">{t("planning.endForever")}</option>
                </select>
                {endMode === "count" && (
                  <input
                    type="number"
                    min={1}
                    value={recCount}
                    onChange={(e) => setRecCount(e.target.value)}
                    className={inputCls}
                    placeholder={t("planning.occurrences")}
                  />
                )}
                {endMode === "until" && (
                  <input
                    type="date"
                    value={recUntil}
                    onChange={(e) => setRecUntil(e.target.value)}
                    className={inputCls}
                  />
                )}
              </>
            )}
          </div>
        )}
        {formMode !== "rehearsal" && (
          <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
            {formMode === "event" && (
              <select
                value={evKind}
                onChange={(e) => setEvKind(e.target.value as EventKind)}
                className={inputCls}
              >
                {(Object.keys(EVENT_KIND_LABELS) as EventKind[])
                  .filter((k) => k !== "rehearsal")
                  .map((k) => (
                    <option key={k} value={k}>
                      {t(`kinds.${k}`)}
                    </option>
                  ))}
              </select>
            )}
            <select
              value={evSetlistId}
              onChange={(e) => setEvSetlistId(e.target.value)}
              className={inputCls}
            >
              <option value="">{t("planning.noSetlist")}</option>
              {setlists.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name}
                </option>
              ))}
            </select>
          </div>
        )}
        <textarea
          value={notes}
          onChange={(e) => setNotes(e.target.value)}
          placeholder={t("planning.notes")}
          rows={2}
          className={`w-full rounded border p-2 text-sm dark:bg-zinc-900 dark:border-zinc-700`}
        />
      </div>

      {/* Liste chronologique */}
      <ul className="space-y-2">
        {upcoming.map((i) => (
          <li
            key={`${i.isEvent ? "e" : "r"}-${i.id}`}
            className="rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3"
          >
            <div className="flex items-center gap-3">
              <div className="flex-1">
                <span className="font-medium">{i.title}</span>
                <span className="ml-2 rounded-full bg-zinc-200 dark:bg-zinc-700 px-2 py-0.5 text-xs">
                  {t(`kinds.${i.kind}`)}
                </span>
                {i.recurrence && i.recurrence !== "none" && (
                  <span className="ml-1" title={t("planning.recurrent")}>🔁</span>
                )}
                <div className="text-sm text-zinc-500">
                  {fmtWhen(i.starts_at)}
                  {i.place ? ` · 📍 ${i.place}` : ""}
                  {i.setlistName ? (
                    <>
                      {" · "}{t("planning.setlistLink")}{" "}
                      <GLink
                        href={`/setlists/${i.setlist_id}`}
                        className="text-blue-600 hover:underline"
                      >
                        {i.setlistName}
                      </GLink>
                    </>
                  ) : null}
                  {i.notes ? ` · ${i.notes}` : ""}
                </div>
                {attendanceLine(i)}
                {pollSection(i)}
              </div>
              <div className="flex flex-col">
                <button
                  onClick={() =>
                    downloadIcs(i.id, i.title, i.starts_at, i.place, i.notes)
                  }
                  className="text-xs text-zinc-500 hover:text-zinc-900 dark:hover:text-white"
                  title={t("common.exportIcs")}
                >
                  .ics
                </button>
                <button
                  onClick={() => deleteItem(i)}
                  className="text-xs text-red-500"
                  title={t("common.delete")}
                >
                  🗑
                </button>
              </div>
            </div>
          </li>
        ))}
      </ul>

      {past.length > 0 && (
        <div>
          <button
            onClick={() => setShowPast(!showPast)}
            className="text-sm text-zinc-500 hover:text-zinc-900 dark:hover:text-white"
          >
            {showPast
              ? t("planning.hidePast", { count: past.length })
              : t("planning.showPast", { count: past.length })}
          </button>
          {showPast && (
            <ul className="mt-2 space-y-2 opacity-60">
              {past.reverse().map((i) => (
                <li
                  key={`p-${i.isEvent ? "e" : "r"}-${i.id}`}
                  className="rounded-lg border dark:border-zinc-800 p-3 text-sm"
                >
                  <span className="font-medium">{i.title}</span>{" "}
                  <span className="text-zinc-500">{fmtWhen(i.starts_at)}</span>
                </li>
              ))}
            </ul>
          )}
        </div>
      )}
    </main>
  );
}
