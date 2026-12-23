"use client";

import { from } from "@/lib/group";
import { useEffect, useState } from "react";
import Link from "next/link";
import { loadIdentity, supabase } from "@/lib/supabase";
import { signOutAndReset } from "@/lib/auth";
import { LocaleSwitcher, useI18n } from "@/lib/i18n";

export default function Nav() {
  const { t } = useI18n();
  const [unread, setUnread] = useState(0);
  const [userEmail, setUserEmail] = useState<string | null>(null);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => {
      setUserEmail(data.session?.user?.email ?? null);
    });
    const { data: sub } = supabase.auth.onAuthStateChange((_event, session) => {
      setUserEmail(session?.user?.email ?? null);
    });
    return () => sub.subscription.unsubscribe();
  }, []);

  const logout = async () => {
    await signOutAndReset();
    // Rechargement complet volontaire : efface toutes les données du tenant
    // précédemment chargé en mémoire (post-logout sur poste partagé).
    // eslint-disable-next-line @next/next/no-location-assign-relative-destination
    window.location.assign("/");
  };

  useEffect(() => {
    const me = loadIdentity();
    if (!me) return;
    const load = async () => {
      const { count } = await from("notifications")
        .select("id", { count: "exact", head: true })
        .eq("member_id", me)
        .is("read_at", null);
      setUnread(count ?? 0);
    };
    load();
    const ch = supabase
      .channel("nav-notifications")
      .on(
        "postgres_changes",
        {
          event: "*",
          schema: "public",
          table: "notifications",
          filter: `member_id=eq.${me}`,
        },
        () => load()
      )
      .subscribe();
    return () => {
      supabase.removeChannel(ch);
    };
  }, []);

  const link =
    "text-sm text-zinc-600 dark:text-zinc-300 hover:text-zinc-900 dark:hover:text-white";
  return (
    <nav className="border-b bg-white/80 dark:bg-zinc-950/80 backdrop-blur sticky top-0 z-20">
      <div className="max-w-3xl mx-auto px-8 py-3 flex items-center gap-6">
        <Link href="/" className="font-semibold text-zinc-900 dark:text-white">
          Backline
        </Link>
        <Link href="/" className={link}>
          {t("nav.tracks")}
        </Link>
        <Link href="/setlists" className={link}>
          {t("nav.setlists")}
        </Link>
        <Link href="/tasks" className={link}>
          {t("nav.tasks")}
        </Link>
        <Link href="/planning" className={link}>
          {t("nav.planning")}
        </Link>
        <Link href="/chat" className={link}>
          {t("nav.chat")}
        </Link>
        <Link href="/record" className={link}>
          {t("nav.record")}
        </Link>
        <Link href="/metro" className={link}>
          {t("nav.metro")}
        </Link>
        <Link href="/tuner" className={link}>
          {t("nav.tuner")}
        </Link>
        <Link href="/partitions" className={link}>
          {t("nav.partitions")}
        </Link>
        <Link href="/finances" className={link}>
          {t("nav.finances")}
        </Link>
        <Link href="/forum" className={link}>
          {t("nav.forum")}
        </Link>
        <Link href="/notifications" className={`${link} relative`}>
          🔔
          {unread > 0 && (
            <span className="absolute -top-1.5 -right-3 rounded-full bg-blue-600 px-1.5 py-px text-[10px] text-white">
              {unread}
            </span>
          )}
        </Link>
        <span className="ml-auto flex items-center gap-3">
          <LocaleSwitcher />
          {userEmail ? (
            <button
              onClick={logout}
              className={link}
              title={userEmail}
            >
              {t("nav.logout")}
            </button>
          ) : (
            <Link href="/login" className={link}>
              {t("nav.login")}
            </Link>
          )}
          <Link
            href="/upload"
            className="inline-block rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
          >
            {t("nav.upload")}
          </Link>
        </span>
      </div>
    </nav>
  );
}
