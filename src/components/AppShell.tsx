"use client";

import { from } from "@/lib/group";
import { useEffect, useState, type ReactNode } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import GLink from "@/components/GLink";
import { loadIdentity, supabase } from "@/lib/supabase";
import { LocaleSwitcher, useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import Logo from "@/components/Logo";

type NavItem = { href: string; label: string; badge?: number; public?: boolean };

export default function AppShell({ children }: { children: ReactNode }) {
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

  // Ferme le tiroir mobile à chaque navigation (ajustement pendant le rendu).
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

  const groupLinks: NavItem[] = [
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
    { href: "/forum", label: t("nav.forum"), public: true },
  ];

  const publicLinks: NavItem[] = [
    { href: "/forum", label: t("nav.forum"), public: true },
    { href: "/pricing", label: t("nav.pricing"), public: true },
  ];

  const linkBase =
    "flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-zinc-600 dark:text-zinc-300 hover:bg-zinc-100 dark:hover:bg-zinc-800 hover:text-zinc-900 dark:hover:text-white";
  const linkActive =
    "flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm font-semibold bg-blue-600/15 text-[#FFB224] dark:text-[#FFB224]";

  const renderItem = (l: NavItem) => {
    const cls = isActive(l.href) ? linkActive : linkBase;
    const badge = l.badge ? (
      <span className="ml-auto rounded-full bg-blue-600 px-1.5 py-px text-[10px] font-bold text-[#231803]">
        {l.badge}
      </span>
    ) : null;
    if (l.public) {
      return (
        <Link key={l.href} href={l.href} className={cls}>
          {l.label}
          {badge}
        </Link>
      );
    }
    return (
      <GLink key={l.href} href={l.href} className={cls}>
        {l.label}
        {badge}
      </GLink>
    );
  };

  const burger = (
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
  );

  // Sans groupe (pages publiques) : simple barre supérieure.
  if (!groupId) {
    return (
      <>
        <header className="border-b bg-[#161310]/85 backdrop-blur sticky top-0 z-20">
          <div className="max-w-6xl mx-auto px-4 sm:px-6 lg:px-8 py-3 flex items-center gap-4">
            <Link
              href="/"
              className="flex items-center gap-2 font-semibold text-zinc-900 dark:text-white"
            >
              <Logo size={26} />
              Backline
            </Link>
            <span className="ml-auto hidden md:flex items-center gap-4">
              {publicLinks.map((l) => (
                <Link key={l.href} href={l.href} className="text-sm text-zinc-600 dark:text-zinc-300 hover:text-zinc-900 dark:hover:text-white">
                  {l.label}
                </Link>
              ))}
              {!loggedIn && (
                <Link href="/login" className="text-sm text-zinc-600 dark:text-zinc-300 hover:text-zinc-900 dark:hover:text-white">
                  {t("nav.login")}
                </Link>
              )}
              <Link
                href="/signup"
                className="inline-block rounded bg-blue-600 px-3 py-1.5 text-sm font-semibold text-[#231803] hover:bg-blue-700"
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
              {burger}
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
        </header>
        <main className="w-full min-w-0">{children}</main>
      </>
    );
  }

  return (
    <div className="min-h-full lg:flex">
      {/* Barre mobile */}
      <header className="lg:hidden border-b bg-[#161310]/85 backdrop-blur sticky top-0 z-20">
        <div className="px-4 py-3 flex items-center gap-3">
          <button
            type="button"
            aria-label={t("nav.menu")}
            aria-expanded={open}
            onClick={() => setOpen((v) => !v)}
            className="rounded p-2 text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800"
          >
            {burger}
          </button>
          <GLink href="/" className="flex shrink-0 items-center gap-2 font-semibold text-zinc-900 dark:text-white">
            <Logo size={24} />
            Backline
          </GLink>
          <span className="ml-auto flex items-center gap-2">
            <Link href="/groups" className="rounded p-2 text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800" title={t("nav.myGroups")}>
              👥
            </Link>
            <LocaleSwitcher />
          </span>
        </div>
      </header>

      {/* Tiroir mobile */}
      {open && (
        <div className="lg:hidden fixed inset-0 z-30">
          <div
            className="absolute inset-0 bg-black/50"
            onClick={() => setOpen(false)}
          />
          <aside className="absolute inset-y-0 left-0 w-72 max-w-[85vw] bg-[#161310] border-r border-zinc-200 dark:border-zinc-800 flex flex-col p-3 overflow-y-auto">
            <div className="flex items-center gap-2 px-2 py-2 mb-2">
              <GLink href="/" className="flex items-center gap-2 font-semibold text-zinc-900 dark:text-white">
                <Logo size={24} />
                Backline
              </GLink>
            </div>
            <nav className="flex flex-col gap-1">
              {groupLinks.map(renderItem)}
            </nav>
            <div className="mt-auto pt-3 border-t border-zinc-200 dark:border-zinc-800 flex flex-col gap-1">
              <Link href="/groups" className={linkBase}>
                👥 {t("nav.myGroups")}
              </Link>
              <GLink
                href="/upload"
                className="mt-1 rounded bg-blue-600 px-3 py-2 text-center text-sm font-semibold text-[#231803] hover:bg-blue-700"
              >
                {t("nav.upload")}
              </GLink>
            </div>
          </aside>
        </div>
      )}

      {/* Sidebar desktop */}
      <aside className="hidden lg:flex lg:w-60 xl:w-64 shrink-0 lg:fixed lg:inset-y-0 border-r border-zinc-200 dark:border-zinc-800 bg-[#161310]/85 flex-col p-3 overflow-y-auto">
        <GLink href="/" className="flex items-center gap-2 font-semibold text-zinc-900 dark:text-white px-3 py-3 mb-2">
          <Logo size={28} />
          Backline
        </GLink>
        <nav className="flex flex-col gap-1">
          {groupLinks.map(renderItem)}
        </nav>
        <div className="mt-auto pt-3 border-t border-zinc-200 dark:border-zinc-800 flex flex-col gap-1">
          <Link href="/groups" className={linkBase} title={t("nav.myGroups")}>
            👥 {t("nav.myGroups")}
          </Link>
          <div className="px-3 py-1">
            <LocaleSwitcher />
          </div>
          <GLink
            href="/upload"
            className="mt-1 rounded bg-blue-600 px-3 py-2 text-center text-sm font-semibold text-[#231803] hover:bg-blue-700"
          >
            {t("nav.upload")}
          </GLink>
        </div>
      </aside>

      {/* Contenu : pleine largeur restante, jamais plus étroit que la fenêtre */}
      <div className="w-full min-w-0 flex-1 lg:pl-60 xl:pl-64">
        <main className="w-full min-w-0">{children}</main>
      </div>
    </div>
  );
}
