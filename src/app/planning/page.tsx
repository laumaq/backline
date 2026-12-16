// src/app/planning/page.tsx — agenda du groupe en mode liste :
// boutons « + Répétition » (récurrence), « + Concert », « + Événement » ;
// présence : tous les membres présents par défaut, chacun signale son absence.

"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { loadIdentity, supabase } from "@/lib/supabase";
import { buildIcs } from "@/lib/ics";
import { expandRecurrence, type RecurrenceRule } from "@/lib/recurrence";
import {
  Attendee,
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
  isEvent: boolean;
};

export default function PlanningPage() {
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
      supabase
        .from("rehearsals")
        .select(
          "*, attendees:rehearsal_attendees(member_id, status, member:members!rehearsal_attendees_member_id_fkey(name))"
        )
        .order("starts_at", { ascending: true }),
      supabase
        .from("events")
        .select(
          `*, setlist:setlists!events_setlist_id_fkey(name), attendees:event_attendees(member_id, status, member:members!event_attendees_member_id_fkey(name))`
        )
        .order("starts_at", { ascending: true }),
      supabase.from("setlists").select("id, name").order("name"),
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
    load();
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
    return () => {
      supabase.removeChannel(ch1);
      supabase.removeChannel(ch2);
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
        const head = await supabase
          .from("rehearsals")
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
            await supabase.from("rehearsals").insert({
              title: title.trim() || null,
              starts_at: d.toISOString(),
              place: place.trim() || null,
              notes: notes.trim() || null,
              kind: "rehearsal",
              series_id: head.id,
            });
          }
        }
      } else {
        await supabase.from("events").insert({
          name: title.trim(),
          starts_at: toIso(when),
          place: place.trim() || null,
          setlist_id: evSetlistId || null,
          notes: notes.trim() || null,
          kind: formMode === "concert" ? "concert" : evKind,
        });
      }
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
    await supabase.from(table).upsert(
      { [fk]: id, member_id: me, status },
      { onConflict: `${fk},member_id` }
    );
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
        "Supprimer toute la série récurrente ?\n(Annuler = cette occurrence seule)"
      );
    if (item.isEvent) {
      await supabase.from("events").delete().eq("id", item.id);
    } else if (wholeSeries) {
      await supabase
        .from("rehearsals")
        .delete()
        .or(`id.eq.${item.id},series_id.eq.${item.id}`);
    } else {
      await supabase.from("rehearsals").delete().eq("id", item.id);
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
      isEvent: true,
    })),
  ].sort((a, b) => new Date(a.starts_at).getTime() - new Date(b.starts_at).getTime());

  const now = Date.now() - 24 * 3600 * 1000;
  const upcoming = items.filter((i) => new Date(i.starts_at).getTime() >= now);
  const past = items.filter((i) => new Date(i.starts_at).getTime() < now);

  const attendanceLine = (item: AgendaItem) => {
    const a = item.attendees;
    const me = loadIdentity();
    const my = a.find((x) => x.member_id === me)?.status ?? "yes";
    // Par défaut tout le monde est présent.
    const summary =
      a.length === 0
        ? "tous présents (par défaut)"
        : `${a.filter((x) => x.status === "yes").length} oui · ${a.filter((x) => x.status === "maybe").length} peut-être · ${a.filter((x) => x.status === "no").length} absents`;
    return (
      <div className="mt-1 flex items-center gap-2 text-xs text-zinc-500">
        <span>Présence : {summary}</span>
        <span className="ml-auto flex gap-1">
          {(["yes", "maybe", "no"] as const).map((st) => (
            <button
              key={st}
              onClick={() => setMyAttendance(item.isEvent, item.id, st)}
              className={`rounded border px-1.5 py-0.5 ${my === st ? "border-blue-600 text-blue-600" : "dark:border-zinc-700"}`}
              title={st === "yes" ? "Présent" : st === "maybe" ? "Peut-être" : "Absent"}
            >
              {st === "yes" ? "✓" : st === "maybe" ? "?" : "✗"}
            </button>
          ))}
        </span>
      </div>
    );
  };

  const inputCls =
    "rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700";

  return (
    <main className="max-w-3xl mx-auto p-8 space-y-6">
      <h1 className="text-3xl font-bold">Agenda</h1>
      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">Chargement…</p>}

      {/* Boutons d'ajout */}
      <div className="flex gap-2">
        {(
          [
            ["rehearsal", "🔁 + Répétition"],
            ["concert", "⭐ + Concert"],
            ["event", "📅 + Événement"],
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
            placeholder={formMode === "rehearsal" ? "Titre (opt.)" : "Nom"}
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
            placeholder="Lieu"
            className={inputCls}
          />
          <button
            onClick={add}
            disabled={busy || !when || (formMode !== "rehearsal" && !title.trim())}
            className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
          >
            Ajouter
          </button>
        </div>
        {formMode === "rehearsal" && (
          <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
            <select
              value={recurrence}
              onChange={(e) => setRecurrence(e.target.value as RecurrenceRule)}
              className={inputCls}
            >
              <option value="none">Sans récurrence</option>
              <option value="daily">Quotidienne</option>
              <option value="weekly">Hebdomadaire</option>
              <option value="monthly">Mensuelle</option>
            </select>
            {recurrence !== "none" && (
              <>
                <select
                  value={endMode}
                  onChange={(e) => setEndMode(e.target.value as typeof endMode)}
                  className={inputCls}
                >
                  <option value="count">Nombre d'occurrences</option>
                  <option value="until">Jusqu'à une date</option>
                  <option value="forever">Sans fin (52 sem.)</option>
                </select>
                {endMode === "count" && (
                  <input
                    type="number"
                    min={1}
                    value={recCount}
                    onChange={(e) => setRecCount(e.target.value)}
                    className={inputCls}
                    placeholder="Occurrences"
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
                      {EVENT_KIND_LABELS[k]}
                    </option>
                  ))}
              </select>
            )}
            <select
              value={evSetlistId}
              onChange={(e) => setEvSetlistId(e.target.value)}
              className={inputCls}
            >
              <option value="">Aucune setlist</option>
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
          placeholder="Notes"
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
                  {EVENT_KIND_LABELS[i.kind] ?? i.kind}
                </span>
                {i.recurrence && i.recurrence !== "none" && (
                  <span className="ml-1" title="Récurrent">🔁</span>
                )}
                <div className="text-sm text-zinc-500">
                  {fmtWhen(i.starts_at)}
                  {i.place ? ` · 📍 ${i.place}` : ""}
                  {i.setlistName ? (
                    <>
                      {" · setlist "}
                      <Link
                        href={`/setlists/${i.setlist_id}`}
                        className="text-blue-600 hover:underline"
                      >
                        {i.setlistName}
                      </Link>
                    </>
                  ) : null}
                  {i.notes ? ` · ${i.notes}` : ""}
                </div>
                {attendanceLine(i)}
              </div>
              <div className="flex flex-col">
                <button
                  onClick={() =>
                    downloadIcs(i.id, i.title, i.starts_at, i.place, i.notes)
                  }
                  className="text-xs text-zinc-500 hover:text-zinc-900 dark:hover:text-white"
                  title="Exporter .ics"
                >
                  .ics
                </button>
                <button
                  onClick={() => deleteItem(i)}
                  className="text-xs text-red-500"
                  title="Supprimer"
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
              ? `Masquer les ${past.length} date(s) passée(s)`
              : `Voir les ${past.length} date(s) passée(s)`}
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
