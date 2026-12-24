// Page /finances — mouvements d'argent du groupe et soldes par membre.
// Solde positif = le groupe doit au membre / il détient de la trésorerie.
"use client";

import { useEffect, useState } from "react";
import { from, groupPayload } from "@/lib/group";
import { loadIdentity } from "@/lib/supabase";
import { computeBalances, groupCash, type Balance } from "@/lib/finances";

type FinanceRow = {
  id: string;
  kind: "expense" | "income" | "reimbursement";
  label: string;
  amount: number;
  currency: string;
  paid_by: string | null;
  paid_to: string | null;
  event_id: string | null;
  category: string | null;
  happened_at: string;
  notes: string | null;
};

type Member = { id: string; name: string };
type EventRow = { id: string; name: string };

export default function FinancesPage() {
  const [rows, setRows] = useState<FinanceRow[]>([]);
  const [members, setMembers] = useState<Member[]>([]);
  const [events, setEvents] = useState<EventRow[]>([]);
  const [balances, setBalances] = useState<Balance[]>([]);
  const [error, setError] = useState<string | null>(null);

  // formulaire
  const [kind, setKind] = useState<FinanceRow["kind"]>("expense");
  const [label, setLabel] = useState("");
  const [amount, setAmount] = useState("");
  const [paidBy, setPaidBy] = useState("");
  const [paidTo, setPaidTo] = useState("");
  const [eventId, setEventId] = useState("");
  const [category, setCategory] = useState("");
  const [date, setDate] = useState(() => new Date().toISOString().slice(0, 10));

  const load = () =>
    Promise.all([
      from("finances").select("*").order("happened_at", { ascending: false }),
      from("members").select("id, name").order("name"),
      from("events").select("id, name").order("starts_at", { ascending: false }),
    ]).then(([r, m, e]) => {
      if (r.error) setError(r.error.message);
      else {
        setRows(r.data ?? []);
        setBalances(computeBalances(r.data ?? [], m.data ?? []));
      }
      setMembers(m.data ?? []);
      setEvents(e.data ?? []);
    });

  useEffect(() => {
    load();
  }, []);

  const submit = async () => {
    setError(null);
    const a = parseFloat(amount.replace(",", "."));
    if (!label.trim() || !Number.isFinite(a) || a <= 0) {
      setError("Libellé et montant > 0 requis");
      return;
    }
    const { error: err } = await from("finances").insert(
      groupPayload("finances", {
        kind,
        label: label.trim(),
        amount: a,
        currency: "EUR",
        paid_by: paidBy || null,
        paid_to: kind === "reimbursement" ? paidTo || null : null,
        event_id: eventId || null,
        category: category.trim() || null,
        happened_at: date,
        notes: null,
      }),
    );
    if (err) setError(err.message);
    else {
      setLabel("");
      setAmount("");
      setPaidTo("");
      load();
    }
  };

  const remove = async (id: string) => {
    await from("finances").delete().eq("id", id);
    load();
  };

  const cash = groupCash(rows);
  const me = loadIdentity();

  return (
    <main className="w-full max-w-5xl mx-auto px-8 py-8">
      <h1 className="text-2xl font-semibold mb-1">Finances du groupe</h1>
      <p className="text-sm text-zinc-500 mb-6">
        Trésorerie constatée : <strong>{cash.toFixed(2)} €</strong> — soldes par
        membre ci-dessous (positif = le groupe lui doit / il détient des fonds).
      </p>

      <section className="rounded-xl border p-4 mb-8 bg-white dark:bg-zinc-950">
        <h2 className="font-semibold mb-3">Ajouter un mouvement</h2>
        <div className="grid sm:grid-cols-2 gap-2">
          <select
            value={kind}
            onChange={(e) => setKind(e.target.value as FinanceRow["kind"])}
            className="rounded border px-2 py-1.5 bg-transparent"
          >
            <option value="expense">Dépense</option>
            <option value="income">Recette</option>
            <option value="reimbursement">Remboursement</option>
          </select>
          <input
            value={label}
            onChange={(e) => setLabel(e.target.value)}
            placeholder="Libellé (ex. essence, sono, bières…)"
            className="rounded border px-2 py-1.5 bg-transparent"
          />
          <input
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
            placeholder="Montant (€)"
            inputMode="decimal"
            className="rounded border px-2 py-1.5 bg-transparent"
          />
          <select
            value={paidBy}
            onChange={(e) => setPaidBy(e.target.value)}
            className="rounded border px-2 py-1.5 bg-transparent"
          >
            <option value="">{kind === "income" ? "Encaissé par…" : "Payé par…"}</option>
            {members.map((m) => (
              <option key={m.id} value={m.id}>{m.name}</option>
            ))}
          </select>
          {kind === "reimbursement" && (
            <select
              value={paidTo}
              onChange={(e) => setPaidTo(e.target.value)}
              className="rounded border px-2 py-1.5 bg-transparent"
            >
              <option value="">Remboursé à…</option>
              {members.map((m) => (
                <option key={m.id} value={m.id}>{m.name}</option>
              ))}
            </select>
          )}
          <select
            value={eventId}
            onChange={(e) => setEventId(e.target.value)}
            className="rounded border px-2 py-1.5 bg-transparent"
          >
            <option value="">Sans événement</option>
            {events.map((ev) => (
              <option key={ev.id} value={ev.id}>{ev.name}</option>
            ))}
          </select>
          <input
            value={category}
            onChange={(e) => setCategory(e.target.value)}
            placeholder="Catégorie (transport, matos…)"
            className="rounded border px-2 py-1.5 bg-transparent"
          />
          <input
            type="date"
            value={date}
            onChange={(e) => setDate(e.target.value)}
            className="rounded border px-2 py-1.5 bg-transparent"
          />
        </div>
        <button
          onClick={submit}
          className="mt-3 rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
        >
          Ajouter
        </button>
        {error && <p className="mt-2 text-sm text-red-600">{error}</p>}
      </section>

      <section className="mb-8">
        <h2 className="font-semibold mb-2">Soldes par membre</h2>
        <ul className="rounded-xl border divide-y bg-white dark:bg-zinc-950">
          {balances.map((b) => (
            <li key={b.member_id} className="px-4 py-2 flex justify-between text-sm">
              <span>
                {b.name}
                {b.member_id === me && <span className="text-zinc-400"> (moi)</span>}
              </span>
              <span className={b.balance >= 0 ? "text-green-600" : "text-red-600"}>
                {b.balance >= 0 ? "+" : ""}{b.balance.toFixed(2)} €
              </span>
            </li>
          ))}
          {balances.length === 0 && <li className="px-4 py-2 text-sm text-zinc-500">Aucun membre</li>}
        </ul>
      </section>

      <section>
        <h2 className="font-semibold mb-2">Mouvements</h2>
        <ul className="rounded-xl border divide-y bg-white dark:bg-zinc-950">
          {rows.map((r) => (
            <li key={r.id} className="px-4 py-2 text-sm flex justify-between gap-2">
              <span>
                <span className="text-zinc-400">{r.happened_at}</span> —{" "}
                <span className="font-medium">
                  {r.kind === "expense" ? "Dépense" : r.kind === "income" ? "Recette" : "Remb."}
                </span>{" "}
                {r.label}
                {r.category && <span className="text-zinc-400"> ({r.category})</span>}
              </span>
              <span className="flex items-center gap-3">
                <span className={r.kind === "income" ? "text-green-600" : "text-red-600"}>
                  {r.kind === "income" ? "+" : "−"}{Number(r.amount).toFixed(2)} {r.currency}
                </span>
                <button onClick={() => remove(r.id)} className="text-zinc-400 hover:text-red-600">✕</button>
              </span>
            </li>
          ))}
          {rows.length === 0 && <li className="px-4 py-2 text-sm text-zinc-500">Aucun mouvement</li>}
        </ul>
      </section>
    </main>
  );
}
