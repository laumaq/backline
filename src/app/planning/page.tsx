// src/app/planning/page.tsx

"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { loadIdentity, supabase } from "@/lib/supabase";
import { frDateTime } from "@/lib/format";
import { buildIcs } from "@/lib/ics";
import { Attendee, Event, EventKind, EVENT_KIND_LABELS, Rehearsal, Setlist } from "@/lib/types";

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

const downloadIcs = (uid: string, summary: string, startsAt: string, place: string | null, notes: string | null) => {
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

export default function PlanningPage() {
  const [rehearsals, setRehearsals] = useState<Rehearsal[]>([]);
  const [events, setEvents] = useState<Event[]>([]);
  const [setlists, setSetlists] = useState<Setlist[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [now] = useState(() => Date.now());

  // formulaires
  const [rhTitle, setRhTitle] = useState("");
  const [rhWhen, setRhWhen] = useState("");
  const [rhPlace, setRhPlace] = useState("");
  const [rhNotes, setRhNotes] = useState("");
  const [evName, setEvName] = useState("");
  const [rhKind, setRhKind] = useState<EventKind>("rehearsal");
  const [evKind, setEvKind] = useState<EventKind>("concert");
  const [evWhen, setEvWhen] = useState("");
  const [evPlace, setEvPlace] = useState("");
  const [evSetlistId, setEvSetlistId] = useState("");
  const [evNotes, setEvNotes] = useState("");

  const load = () => {
    Promise.all([
      supabase
        .from("rehearsals")
        .select("*")
        .order("starts_at", { ascending: true }),
      supabase
        .from("events")
        .select(`*, setlist:setlists!events_setlist_id_fkey(name), attendees:event_attendees(member_id, status, member:members!event_attendees_member_id_fkey(name))`)
        .order("starts_at", { ascending: true }),
      supabase.from("setlists").select("id, name").order("name"),
    ]).then(([r, e, s]) => {
      if (r.error || e.error || s.error) setError((r.error ?? e.error ?? s.error)!.message);
      else {
        setRehearsals((r.data as Rehearsal[]) || []);
        setEvents((e.data as unknown as Event[]) || []);
        setSetlists((s.data as Setlist[]) || []);
      }
      setLoading(false);
    });
  };

  useEffect(() => {
    load();
    const ch1 = supabase
      .channel("rehearsals")
      .on("postgres_changes", { event: "*", schema: "public", table: "rehearsals" }, () => load())
      .subscribe();
    const ch2 = supabase
      .channel("events")
      .on("postgres_changes", { event: "*", schema: "public", table: "events" }, () => load())
      .subscribe();
    return () => {
      supabase.removeChannel(ch1);
      supabase.removeChannel(ch2);
    };
     
  }, []);

  const toIso = (local: string) => new Date(local).toISOString();

  const setMyAttendance = async (
    kind: "rehearsal" | "event",
    id: string,
    status: "yes" | "no" | "maybe"
  ) => {
    const me = loadIdentity();
    if (!me) return;
    const table = kind === "rehearsal" ? "rehearsal_attendees" : "event_attendees";
    const fk = kind === "rehearsal" ? "rehearsal_id" : "event_id";
    await supabase.from(table).upsert(
      { [fk]: id, member_id: me, status },
      { onConflict: `${fk},member_id` }
    );
    load();
  };

  const attendanceLine = (
    kind: "rehearsal" | "event",
    id: string,
    attendees: Attendee[] | undefined
  ) => {
    const a = attendees ?? [];
    const yes = a.filter((x) => x.status === "yes").length;
    const me = loadIdentity();
    const my = a.find((x) => x.member_id === me)?.status;
    return (
      <div className="mt-1 flex items-center gap-2 text-xs text-zinc-500">
        <span>Présents {yes}</span>
        <span className="flex gap-1">
          {(["yes", "maybe", "no"] as const).map((st) => (
            <button
              key={st}
              onClick={() => setMyAttendance(kind, id, st)}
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

  const addRehearsal = async () => {
    if (!rhWhen || busy) return;
    setBusy(true);
    setError(null);
    const { error: err } = await supabase.from("rehearsals").insert({
      title: rhTitle.trim() || null,
      starts_at: toIso(rhWhen),
      place: rhPlace.trim() || null,
      notes: rhNotes.trim() || null,
      kind: rhKind,
    });
    setBusy(false);
    if (err) {
      setError(err.message);
      return;
    }
    setRhTitle("");
    setRhWhen("");
    setRhPlace("");
    setRhNotes("");
    setRhKind("rehearsal");
    load();
  };

  const addEvent = async () => {
    if (!evName.trim() || !evWhen || busy) return;
    setBusy(true);
    setError(null);
    const { error: err } = await supabase.from("events").insert({
      name: evName.trim(),
      starts_at: toIso(evWhen),
      place: evPlace.trim() || null,
      setlist_id: evSetlistId || null,
      notes: evNotes.trim() || null,
      kind: evKind,
    });
    setBusy(false);
    if (err) {
      setError(err.message);
      return;
    }
    setEvName("");
    setEvWhen("");
    setEvPlace("");
    setEvSetlistId("");
    setEvNotes("");
    setEvKind("concert");
    load();
  };

  const removeRehearsal = async (id: string) => {
    await supabase.from("rehearsals").delete().eq("id", id);
    load();
  };
  const removeEvent = async (id: string) => {
    await supabase.from("events").delete().eq("id", id);
    load();
  };

  const upcoming = <T extends { starts_at: string }>(list: T[]) =>
    list.filter((x) => new Date(x.starts_at).getTime() >= now - 24 * 3600 * 1000);
  const past = <T extends { starts_at: string }>(list: T[]) =>
    list.filter((x) => new Date(x.starts_at).getTime() < now - 24 * 3600 * 1000);

  const renderWhen = (iso: string) => (
    <span className="text-sm text-zinc-500">{fmtWhen(iso)}</span>
  );

  return (
    <main className="max-w-3xl mx-auto p-8 space-y-8">
      <h1 className="text-3xl font-bold">Planning</h1>
      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">Chargement…</p>}

      <section className="space-y-3">
        <h2 className="text-xl font-semibold">🎵 Répétitions</h2>
        <div className="rounded-lg border p-4 space-y-2 dark:border-zinc-800">
          <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
            <input
              value={rhTitle}
              onChange={(e) => setRhTitle(e.target.value)}
              placeholder="Titre (opt.)"
              className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            />
            <input
              type="datetime-local"
              value={rhWhen}
              onChange={(e) => setRhWhen(e.target.value)}
              className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            />
            <input
              value={rhPlace}
              onChange={(e) => setRhPlace(e.target.value)}
              placeholder="Lieu"
              className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            />
            <select
              value={rhKind}
              onChange={(e) => setRhKind(e.target.value as EventKind)}
              className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            >
              {(Object.keys(EVENT_KIND_LABELS) as EventKind[]).map((k) => (
                <option key={k} value={k}>{EVENT_KIND_LABELS[k]}</option>
              ))}
            </select>
            <button
              onClick={addRehearsal}
              disabled={busy || !rhWhen}
              className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
            >
              Ajouter
            </button>
          </div>
          <textarea
            value={rhNotes}
            onChange={(e) => setRhNotes(e.target.value)}
            placeholder="Notes (morceaux travaillés…)"
            rows={2}
            className="w-full rounded border p-2 text-sm dark:bg-zinc-900 dark:border-zinc-700"
          />
        </div>
        <ul className="space-y-2">
          {upcoming(rehearsals).map((r) => (
            <li
              key={r.id}
              className="flex items-center gap-3 rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3"
            >
              <div className="flex-1">
                <span className="font-medium">{r.title ?? "Répétition"}</span>
                <span className="ml-2 rounded-full bg-zinc-200 dark:bg-zinc-700 px-2 py-0.5 text-xs">
                  {EVENT_KIND_LABELS[r.kind] ?? r.kind}
                </span>
                <div className="text-sm text-zinc-500">
                  {renderWhen(r.starts_at)}
                  {r.place ? ` · 📍 ${r.place}` : ""}
                  {r.notes ? ` · ${r.notes}` : ""}
                </div>
                {attendanceLine("rehearsal", r.id, r.attendees)}
              </div>
              <button
                onClick={() => downloadIcs(r.id, r.title ?? "Répétition", r.starts_at, r.place, r.notes)}
                className="rounded border px-2 py-1 text-xs dark:border-zinc-700"
                title="Ajouter à mon calendrier (.ics)"
              >
                .ics
              </button>
              <button
                onClick={() => removeRehearsal(r.id)}
                className="rounded border px-2 text-xs text-red-600 dark:border-zinc-700"
              >
                ✕
              </button>
            </li>
          ))}
          {past(rehearsals).length > 0 && (
            <details className="text-sm text-zinc-500">
              <summary className="cursor-pointer select-none">
                {past(rehearsals).length} répétition(s) passée(s)
              </summary>
              <ul className="mt-2 space-y-1">
                {past(rehearsals).map((r) => (
                  <li key={r.id} className="flex items-center gap-2">
                    <span className="line-through">
                      {r.title ?? "Répétition"} — {frDateTime(r.starts_at)}
                    </span>
                    <button
                      onClick={() => removeRehearsal(r.id)}
                      className="rounded border px-1.5 text-xs text-red-600 dark:border-zinc-700"
                    >
                      ✕
                    </button>
                  </li>
                ))}
              </ul>
            </details>
          )}
        </ul>
      </section>

      <section className="space-y-3">
        <h2 className="text-xl font-semibold">🎤 Événements</h2>
        <div className="rounded-lg border p-4 space-y-2 dark:border-zinc-800">
          <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
            <input
              value={evName}
              onChange={(e) => setEvName(e.target.value)}
              placeholder="Nom"
              className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            />
            <input
              type="datetime-local"
              value={evWhen}
              onChange={(e) => setEvWhen(e.target.value)}
              className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            />
            <input
              value={evPlace}
              onChange={(e) => setEvPlace(e.target.value)}
              placeholder="Lieu"
              className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
            />
            <select
              value={evSetlistId}
              onChange={(e) => setEvSetlistId(e.target.value)}
              className="rounded border p-2 bg-white dark:bg-zinc-900 dark:border-zinc-700"
            >
              <option value="">Aucune setlist</option>
              {setlists.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name}
                </option>
              ))}
            </select>
            <select
              value={evKind}
              onChange={(e) => setEvKind(e.target.value as EventKind)}
              className="rounded border p-2 bg-white dark:bg-zinc-900 dark:border-zinc-700"
            >
              {(Object.keys(EVENT_KIND_LABELS) as EventKind[]).map((k) => (
                <option key={k} value={k}>{EVENT_KIND_LABELS[k]}</option>
              ))}
            </select>
          </div>
          <div className="flex gap-2">
            <textarea
              value={evNotes}
              onChange={(e) => setEvNotes(e.target.value)}
              placeholder="Notes (set, rappels…)"
              rows={2}
              className="flex-1 rounded border p-2 text-sm dark:bg-zinc-900 dark:border-zinc-700"
            />
            <button
              onClick={addEvent}
              disabled={busy || !evName.trim() || !evWhen}
              className="self-end rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
            >
              Ajouter
            </button>
          </div>
        </div>
        <ul className="space-y-2">
          {upcoming(events).map((e) => (
            <li
              key={e.id}
              className="flex items-center gap-3 rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 p-3"
            >
              <div className="flex-1">
                <span className="font-medium">{e.name}</span>
                <span className="ml-2 rounded-full bg-zinc-200 dark:bg-zinc-700 px-2 py-0.5 text-xs">
                  {EVENT_KIND_LABELS[e.kind] ?? e.kind}
                </span>
                <div className="text-sm text-zinc-500">
                  {renderWhen(e.starts_at)}
                  {e.place ? ` · 📍 ${e.place}` : ""}
                  {e.setlist ? (
                    <>
                      {" · setlist "}
                      <Link
                        href={`/setlists/${e.setlist_id}`}
                        className="text-blue-600 hover:underline"
                      >
                        {e.setlist.name}
                      </Link>
                    </>
                  ) : null}
                  {e.notes ? ` · ${e.notes}` : ""}
                </div>
                {attendanceLine("event", e.id, e.attendees)}
              </div>
              <button
                onClick={() => downloadIcs(e.id, e.name, e.starts_at, e.place, e.notes)}
                className="rounded border px-2 py-1 text-xs dark:border-zinc-700"
                title="Ajouter à mon calendrier (.ics)"
              >
                .ics
              </button>
              <button
                onClick={() => removeEvent(e.id)}
                className="rounded border px-2 text-xs text-red-600 dark:border-zinc-700"
              >
                ✕
              </button>
            </li>
          ))}
        </ul>
      </section>
    </main>
  );
}
