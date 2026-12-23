// Dashboard /[groupId] — page d'accueil du groupe : nom du groupe, raccourcis
// vers les outils et derniers morceaux ajoutés.
"use client";

import { useEffect, useState } from "react";
import { useParams } from "next/navigation";
import { from } from "@/lib/group";
import GLink from "@/components/GLink";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import { frDate } from "@/lib/format";
import type { Track } from "@/lib/types";

const TOOLS = [
  "nav.tracks",
  "nav.setlists",
  "nav.planning",
  "nav.tasks",
  "nav.chat",
  "nav.finances",
  "nav.partitions",
  "nav.metro",
  "nav.tuner",
  "nav.record",
] as const;

const TOOL_PATH: Record<string, string> = {
  "nav.tracks": "/tracks",
  "nav.setlists": "/setlists",
  "nav.planning": "/planning",
  "nav.tasks": "/tasks",
  "nav.chat": "/chat",
  "nav.finances": "/finances",
  "nav.partitions": "/partitions",
  "nav.metro": "/metro",
  "nav.tuner": "/tuner",
  "nav.record": "/record",
};

export default function DashboardPage() {
  const { t } = useI18n();
  const { gpath: gp } = useGroup();
  const params = useParams<{ groupId: string }>();
  const [groupName, setGroupName] = useState("");
  const [tracks, setTracks] = useState<Track[]>([]);

  useEffect(() => {
    from("groups")
      .select("name")
      .eq("id", params.groupId)
      .maybeSingle()
      .then(({ data }) => {
        if (data) setGroupName((data as { name: string }).name);
      });
    from("tracks")
      .select("id, title, recording_date, status")
      .order("recording_date", { ascending: false })
      .limit(5)
      .then(({ data }) => setTracks((data as Track[]) || []));
  }, [params.groupId]);

  return (
    <main className="max-w-5xl mx-auto p-6 space-y-8">
      <header>
        <h1 className="text-2xl font-bold">
          {t("dash.title")} — {groupName}
        </h1>
        <p className="text-sm text-zinc-500">
          {t("dash.subtitle")} {groupName}
        </p>
      </header>

      <section className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-3">
        {TOOLS.map((k) => (
          <GLink
            key={k}
            href={gp(TOOL_PATH[k])}
            className="rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 p-4 text-center text-sm font-medium hover:border-blue-400 hover:bg-blue-50 dark:hover:bg-blue-950"
          >
            {t(k)}
          </GLink>
        ))}
      </section>

      <section>
        <div className="flex items-baseline justify-between mb-3">
          <h2 className="text-lg font-semibold">{t("dash.recentTracks")}</h2>
          <GLink href={gp("/tracks")} className="text-sm text-blue-600">
            {t("dash.openTracks")}
          </GLink>
        </div>
        {tracks.length === 0 ? (
          <p className="text-sm text-zinc-500">{t("dash.noTracks")}</p>
        ) : (
          <ul className="divide-y divide-zinc-200 dark:divide-zinc-800 border rounded-xl dark:border-zinc-800">
            {tracks.map((tr) => (
              <li key={tr.id}>
                <GLink
                  href={gp(`/tracks/${tr.id}`)}
                  className="flex items-center justify-between px-4 py-3 hover:bg-zinc-50 dark:hover:bg-zinc-900"
                >
                  <span className="font-medium">{tr.title}</span>
                  <span className="text-xs text-zinc-500">
                    {frDate(tr.recording_date)}
                  </span>
                </GLink>
              </li>
            ))}
          </ul>
        )}
      </section>
    </main>
  );
}
