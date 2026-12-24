"use client";

import { from } from "@/lib/group";
import { useEffect, useState } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import GLink from "@/components/GLink";
import { loadIdentity, supabase } from "@/lib/supabase";
import { LocaleSwitcher, useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import Logo from "@/components/Logo";

export default function Nav() {
  const { t } = useI18n();
  const { groupId, gpath: gp } = useGroup();
  const pathname = usePathname();
  const [unread, setUnread] = useState(0);
  const [loggedIn, setLoggedIn] = useState(false);
  const [open, setOpen] = useState(false);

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

  // Ferme le menu mobile à chaque navigation (ajustement pendant le rendu).
  const [prevPath, setPrevPath] = useState(pathname);
  if (prevPath !== pathname) {
    setPrevPath(pathname);
    setOpen(false);
  }

  const isActive = (href: string) => {
    const p = gp(href);
    if (href === "/") return pathname === p || pathname === `/${groupId}`;
    return pathname === p || pathname?.startsWith(`${p}/`);
  };

  const link =
    "text-sm text-zinc-600 dark:text-zinc-300 hover:text-zinc-900 dark:hover:text-white";
  const active =
    "text-sm font-semibold text-[#FFB224] dark:text-[#FFB224]";

  const groupLinks: { href: string; label: string; badge?: number }[] = [
    { href: "/", label: t("nav.dashboard") },
    { href: "/tracks", label: t("nav.tracks") },
    { href: "/setlists", label: t("nav.setlists") },
    { href: "/tasks", label: t("nav.tasks") },
    { href: "/planning", label: t("nav.planning") },
    { href: "/chat", label: t("nav.chat") },
    { href: "/finances", label: t("nav.finances") },
    { href: "/partitions", label: t("nav.partitions") },
    { href: "/metro", label: t("nav.metro") },
    { href: "/tuner", label: t("nav.tuner") },
    { href: "/record", label: t("nav.record") },
    { href: "/notifications", label: t("nav.notifications"), badge: unread },
  ];

  const publicLinks: { href: string; label: string }[] = [
    { href: "/forum", label: t("nav.forum") },
    { href: "/pricing", label: t("nav.pricing") },
  ];

  // Sans groupe (pages publiques) : nav minimale logo + menu.
  if (!groupId) {
    return (
      <nav className="border-b bg-[#161310]/85 backdrop-blur sticky top-0 z-20">
        <div className="max-w-5xl mx-auto px-4 sm:px-8 py-3 flex items-center gap-4">
          <Link
            href="/"
            className="flex items-center gap-2 font-semibold text-zinc-900 dark:text-white"
          >
            <Logo size={26} />
            Backline
          </Link>
          <span className="ml-auto hidden md:flex items-center gap-4">
            {publicLinks.map((l) => (
              <Link key={l.href} href={l.href} className={link}>
                {l.label}
              </Link>
            ))}
            {!loggedIn && (
              <Link href="/login" className={link}>
                {t("nav.login")}
              </Link>
            )}
            <Link
              href="/signup"
              className="inline-block rounded bg-blue-600 px-3 py-1.5 text-sm text-[#231803] font-semibold hover:bg-blue-700"
            >
              {t("nav.signup")}
            </Link>
            <LocaleSwitcher />
          </span>
          <button
            type="button"
            aria-label={t("nav.menu")}
            aria-expanded={open}
            onClick={() => setOpen((v) => !v)}
            className="ml-auto md:hidden rounded p-2 text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
          >
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round">
              {open ? (
                <>
                  <line x1="5" y1="5" x2="19" y2="19" />
                  <line x1="19" y1="5" x2="5" y2="19" />
                </>
              ) : (
                <>
                  <line x1="4" y1="7" x2="20" y2="7" />
                  <line x1="4" y1="12" x2="20" y2="12" />
                  <line x1="4" y1="17" x2="20" y2="17" />
                </>
              )}
            </svg>
          </button>
        </div>
        {open && (
          <div className="md:hidden border-t border-zinc-200 dark:border-zinc-800 px-4 py-2 flex flex-col">
            {publicLinks.map((l) => (
              <Link
                key={l.href}
                href={l.href}
                className="rounded px-2 py-2.5 text-sm text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
              >
                {l.label}
              </Link>
            ))}
            {!loggedIn && (
              <Link
                href="/login"
                className="rounded px-2 py-2.5 text-sm text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
              >
                {t("nav.login")}
              </Link>
            )}
            <Link
              href="/signup"
              className="mt-1 rounded bg-blue-600 px-3 py-2 text-center text-sm font-semibold text-[#231803]"
            >
              {t("nav.signup")}
            </Link>
            <div className="px-2 py-2">
              <LocaleSwitcher />
            </div>
          </div>
        )}
      </nav>
    );
  }

  return (
    <nav className="border-b bg-[#161310]/85 backdrop-blur sticky top-0 z-20">
      <div className="max-w-5xl mx-auto px-4 sm:px-8 py-3 flex items-center gap-4">
        <GLink
          href="/"
          className="flex items-center gap-2 font-semibold text-zinc-900 dark:text-white shrink-0"
        >
          <Logo size={26} />
          Backline
        </GLink>
        <div className="hidden lg:flex items-center gap-4 min-w-0">
          {groupLinks.map((l) => (
            <GLink
              key={l.href}
              href={l.href}
              className={`${isActive(l.href) ? active : link} whitespace-nowrap relative`}
            >
              {l.label}
              {l.badge ? (
                <span className="absolute -top-1.5 -right-3 rounded-full bg-blue-600 px-1.5 py-px text-[10px] text-[#231803] font-bold">
                  {l.badge}
                </span>
              ) : null}
            </GLink>
          ))}
          <Link href="/forum" className={link}>
            {t("nav.forum")}
          </Link>
        </div>
        <span className="ml-auto hidden lg:flex items-center gap-3 shrink-0">
          <Link href="/groups" className={link} title={t("nav.myGroups")}>
            👥
          </Link>
          <LocaleSwitcher />
          <GLink
            href="/upload"
            className="inline-block rounded bg-blue-600 px-3 py-1.5 text-sm font-semibold text-[#231803] hover:bg-blue-700"
          >
            {t("nav.upload")}
          </GLink>
        </span>
        <button
          type="button"
          aria-label={t("nav.menu")}
          aria-expanded={open}
          onClick={() => setOpen((v) => !v)}
          className="ml-auto lg:hidden rounded p-2 text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
        >
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round">
            {open ? (
              <>
                <line x1="5" y1="5" x2="19" y2="19" />
                <line x1="19" y1="5" x2="5" y2="19" />
              </>
            ) : (
              <>
                <line x1="4" y1="7" x2="20" y2="7" />
                <line x1="4" y1="12" x2="20" y2="12" />
                <line x1="4" y1="17" x2="20" y2="17" />
              </>
            )}
          </svg>
        </button>
      </div>
      {open && (
        <div className="lg:hidden border-t border-zinc-200 dark:border-zinc-800 px-4 py-2 grid grid-cols-2 gap-1">
          {groupLinks.map((l) => (
            <GLink
              key={l.href}
              href={l.href}
              className={`rounded px-2 py-2.5 text-sm ${
                isActive(l.href)
                  ? "font-semibold text-[#FFB224] bg-zinc-100 dark:bg-zinc-800"
                  : "text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
              }`}
            >
              {l.label}
              {l.badge ? (
                <span className="ml-1.5 rounded-full bg-blue-600 px-1.5 py-px text-[10px] text-[#231803] font-bold">
                  {l.badge}
                </span>
              ) : null}
            </GLink>
          ))}
          <Link
            href="/forum"
            className="rounded px-2 py-2.5 text-sm text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
          >
            {t("nav.forum")}
          </Link>
          <Link
            href="/groups"
            className="rounded px-2 py-2.5 text-sm text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
          >
            👥 {t("nav.myGroups")}
          </Link>
          <GLink
            href="/upload"
            className="col-span-2 mt-1 rounded bg-blue-600 px-3 py-2 text-center text-sm font-semibold text-[#231803]"
          >
            {t("nav.upload")}
          </GLink>
          <div className="col-span-2 px-2 py-2">
            <LocaleSwitcher />
          </div>
        </div>
      )}
    </nav>
  );
}
