// /groups — sélecteur de groupe (auth requis). Liste les groupes de
// l'utilisateur sous forme de cartes (logo dans un cercle + nom en dessous,
// cliquable -> /[groupId]) + carte « + » pour créer un nouveau groupe.
// Aucun groupe -> formulaire de création en pleine page + aide « compte
// non lié » (members.user_id manquant).
"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { CreateGroupForm, NotLinkedHelp } from "@/components/CreateGroupForm";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import { Splash } from "@/components/Logo";

type MyGroups = {
  user_id: string;
  member: { id: string; group_id: string | null } | null;
  groups: { id: string; name: string; slug: string | null; plan: string }[];
};

const GRADIENTS = [
  "from-indigo-500 to-purple-500",
  "from-sky-500 to-cyan-400",
  "from-rose-500 to-orange-400",
  "from-emerald-500 to-teal-400",
  "from-amber-500 to-yellow-400",
  "from-fuchsia-500 to-pink-500",
];

export default function GroupsPage() {
  const { t } = useI18n();
  const router = useRouter();
  const [state, setState] = useState<"loading" | "ready" | "anon">("loading");
  const [data, setData] = useState<MyGroups | null>(null);
  const [apiError, setApiError] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const { data: s } = await supabase.auth.getSession();
      if (cancelled) return;
      if (!s.session) {
        setState("anon");
        router.replace("/login?next=/groups");
        return;
      }
      const res = await fetch("/api/my-groups", {
        headers: { Authorization: `Bearer ${s.session.access_token}` },
      });
      if (cancelled) return;
      if (res.ok) {
        setData(await res.json());
        setState("ready");
      } else if (res.status === 401) {
        setState("anon");
        router.replace("/login?next=/groups");
      } else {
        // API KO (ex. service role absent) : on reste ici, avec l'erreur
        setApiError(`${res.status} ${res.statusText}`);
        setData(null);
        setState("ready");
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [router]);

  if (state === "loading") return <Splash />;

  const groups = data?.groups ?? [];

  return (
    <main className="max-w-3xl mx-auto p-4 sm:p-6 sm:p-10">
      <h1 className="text-2xl font-bold mb-1">{t("groups.title")}</h1>
      <p className="text-sm text-zinc-500 mb-8">{t("groups.subtitle")}</p>

      {apiError && (
        <p className="mb-6 rounded-lg border border-red-800 bg-red-950/50 p-3 text-sm text-red-300">
          API my-groups: {apiError}
        </p>
      )}

      {groups.length === 0 ? (
        // Aucun groupe : formulaire de création en pleine page
        <CreateGroupForm
          fullPage
          memberMissing={!data?.member}
          userId={data?.user_id ?? ""}
        />
      ) : (
        <div className="grid grid-cols-2 sm:grid-cols-3 gap-6">
          {groups.map((g, i) => (
            <button
              key={g.id}
              onClick={() => router.push(`/${g.id}`)}
              className="group flex flex-col items-center gap-3 p-4 rounded-2xl hover:bg-zinc-100 dark:hover:bg-zinc-900 transition"
            >
              <span
                className={`w-24 h-24 rounded-full bg-gradient-to-br ${GRADIENTS[i % GRADIENTS.length]} flex items-center justify-center text-white text-3xl font-bold shadow-lg group-hover:scale-105 transition`}
              >
                {(g.name || "?").trim().charAt(0).toUpperCase()}
              </span>
              <span className="text-sm font-medium text-center">{g.name}</span>
            </button>
          ))}
          <Link
            href="/groups/new"
            className="flex flex-col items-center gap-3 p-4 rounded-2xl border-2 border-dashed border-zinc-300 dark:border-zinc-700 hover:border-blue-500 hover:bg-blue-50 dark:hover:bg-blue-950 transition"
          >
            <span className="w-24 h-24 rounded-full bg-zinc-200 dark:bg-zinc-800 flex items-center justify-center text-4xl text-zinc-500 dark:text-zinc-400">
              +
            </span>
            <span className="text-sm font-medium text-zinc-600 dark:text-zinc-300">
              {t("groups.newGroup")}
            </span>
          </Link>
        </div>
      )}

      {data && !data.member && groups.length > 0 && (
        <NotLinkedHelp userId={data.user_id} />
      )}
    </main>
  );
}

