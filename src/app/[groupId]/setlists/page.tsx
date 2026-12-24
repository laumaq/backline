// src/app/setlists/page.tsx

"use client";

import { from, groupPayload } from "@/lib/group";
import { useEffect, useState } from "react";
import GLink from "@/components/GLink";
import { useRouter } from "next/navigation";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";

import { frDateTime } from "@/lib/format";
import { Setlist } from "@/lib/types";

export default function SetlistsPage() {
  const { t } = useI18n();
  const { gpath: gp } = useGroup();
  const router = useRouter();
  const [setlists, setSetlists] = useState<Setlist[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [newName, setNewName] = useState("");
  const [busy, setBusy] = useState(false);

  const load = () =>
    from("setlists")
      .select("id, name, created_at")
      .order("created_at", { ascending: false })
      .then(({ data, error }) => {
        if (error) setError(error.message);
        else setSetlists((data as Setlist[]) || []);
        setLoading(false);
      });

  useEffect(() => {
    load();
  }, []);

  const create = async () => {
    if (!newName.trim() || busy) return;
    setBusy(true);
    const { data, error: err } = await from("setlists")
      .insert(groupPayload("setlists", { name: newName.trim() }))
      .select("id")
      .single();
    setBusy(false);
    if (err) {
      setError(err.message);
      return;
    }
    setNewName("");
    if (data) router.push(gp(`/setlists/${data.id}`));
  };

  return (
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-6">
      <h1 className="text-3xl font-bold">{t("setlists.title")}</h1>

      <div className="flex gap-2">
        <input
          value={newName}
          onChange={(e) => setNewName(e.target.value)}
          placeholder={t("setlists.namePh")}
          className="flex-1 rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
          onKeyDown={(e) => e.key === "Enter" && create()}
        />
        <button
          onClick={create}
          disabled={busy || !newName.trim()}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          {t("setlists.create")}
        </button>
      </div>

      {error && <p className="text-red-600">{error}</p>}
      {loading && <p className="text-zinc-500">{t("common.loading")}</p>}

      {!loading && setlists.length === 0 && !error && (
        <p className="text-zinc-500">{t("setlists.empty")}</p>
      )}

      <div className="space-y-2">
        {setlists.map((s) => (
          <GLink
            key={s.id}
            href={`/setlists/${s.id}`}
            className="block rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 shadow-sm p-4 hover:border-blue-400"
          >
            <p className="font-semibold">{s.name}</p>
            <p className="text-xs text-zinc-500">{t("setlists.createdOn")} {frDateTime(s.created_at)}</p>
          </GLink>
        ))}
      </div>
    </main>
  );
}
