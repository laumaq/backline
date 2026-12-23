"use client";

import { from } from "@/lib/group";
import { useEffect, useState } from "react";
import GLink from "@/components/GLink";
import { loadIdentity, supabase } from "@/lib/supabase";
import { LocaleSwitcher, useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import Logo from "@/components/Logo";

export default function Nav() {
  const { t } = useI18n();
  const { groupId, gpath: gp } = useGroup();
  const [unread, setUnread] = useState(0);
  const [loggedIn, setLoggedIn] = useState(false);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setLoggedIn(!!data.session));
    const {
      data: { subscription },
    } = supabase.auth.onAuthStateChange((_event, session) =>
      setLoggedIn(!!session),
    );
    return () => subscription.unsubscribe();
  }, []);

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

  // Sans groupe (pages publiques) : nav minimale logo + login.
  if (!groupId) {
    return (
      <nav className="border-b bg-[#161310]/85 backdrop-blur sticky top-0 z-20">
        <div className="max-w-5xl mx-auto px-8 py-3 flex items-center gap-6">
          <GLink href="/" className="flex items-center gap-2 font-semibold text-zinc-900 dark:text-white">
            <Logo size={26} />
            Backline
          </GLink>
          <span className="ml-auto flex items-center gap-4">
            <GLink href="/forum" className={link}>
              {t("nav.forum")}
            </GLink>
            <GLink href="/pricing" className={link}>
              {t("nav.pricing")}
            </GLink>
            {!loggedIn && (
              <GLink href="/login" className={link}>
                {t("nav.login")}
              </GLink>
            )}
            <GLink
              href="/signup"
              className="inline-block rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
            >
              {t("nav.signup")}
            </GLink>
            <LocaleSwitcher />
          </span>
        </div>
      </nav>
    );
  }

  return (
    <nav className="border-b bg-[#161310]/85 backdrop-blur sticky top-0 z-20">
      <div className="max-w-5xl mx-auto px-8 py-3 flex items-center gap-5 overflow-x-auto">
        <GLink href={gp("/")} className="flex items-center gap-2 font-semibold text-zinc-900 dark:text-white shrink-0">
          <Logo size={26} />
          Backline
        </GLink>
        <GLink href={gp("/")} className={link}>
          {t("nav.dashboard")}
        </GLink>
        <GLink href={gp("/tracks")} className={link}>
          {t("nav.tracks")}
        </GLink>
        <GLink href={gp("/setlists")} className={link}>
          {t("nav.setlists")}
        </GLink>
        <GLink href={gp("/tasks")} className={link}>
          {t("nav.tasks")}
        </GLink>
        <GLink href={gp("/planning")} className={link}>
          {t("nav.planning")}
        </GLink>
        <GLink href={gp("/chat")} className={link}>
          {t("nav.chat")}
        </GLink>
        <GLink href={gp("/finances")} className={link}>
          {t("nav.finances")}
        </GLink>
        <GLink href={gp("/partitions")} className={link}>
          {t("nav.partitions")}
        </GLink>
        <GLink href={gp("/metro")} className={link}>
          {t("nav.metro")}
        </GLink>
        <GLink href={gp("/tuner")} className={link}>
          {t("nav.tuner")}
        </GLink>
        <GLink href={gp("/record")} className={link}>
          {t("nav.record")}
        </GLink>
        <GLink href="/forum" className={link}>
          {t("nav.forum")}
        </GLink>
        <GLink href={gp("/notifications")} className={`${link} relative`}>
          🔔
          {unread > 0 && (
            <span className="absolute -top-1.5 -right-3 rounded-full bg-blue-600 px-1.5 py-px text-[10px] text-white">
              {unread}
            </span>
          )}
        </GLink>
        <span className="ml-auto flex items-center gap-3 shrink-0">
          <GLink href="/groups" className={link} title={t("nav.myGroups")}>
            👥
          </GLink>
          <LocaleSwitcher />
          <GLink
            href={gp("/upload")}
            className="inline-block rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
          >
            {t("nav.upload")}
          </GLink>
        </span>
      </div>
    </nav>
  );
}
