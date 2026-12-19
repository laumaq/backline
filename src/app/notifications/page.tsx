// src/app/notifications/page.tsx — boîte de réception in-app + préférences
// de notification (3 modes : lourd/immédiat, moyen/horaire, léger/quotidien,
// et un toggle par type : commentaire, tâche, agenda, sondage, chat).

"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { loadIdentity, supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import { type NotifMode, type NotifType } from "@/lib/notifications";
import { NotifPrefs, NotifRow } from "@/lib/types";

const fmtWhen = (iso: string) =>
  new Date(iso).toLocaleString("fr-BE", {
    day: "2-digit",
    month: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  });

export default function NotificationsPage() {
  const [me] = useState(() => loadIdentity());
  const [items, setItems] = useState<NotifRow[]>([]);
  const [prefs, setPrefs] = useState<NotifPrefs | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const { t } = useI18n();

  const load = (memberId: string) => {
    if (!memberId) return;
    setLoading(true);
    Promise.all([
      supabase
        .from("notifications")
        .select("*")
        .eq("member_id", memberId)
        .order("created_at", { ascending: false })
        .limit(100),
      supabase
        .from("notification_prefs")
        .select("*")
        .eq("member_id", memberId)
        .maybeSingle(),
    ])
      .then(([n, p]) => {
        setItems((n.data ?? []) as NotifRow[]);
        setPrefs(
          (p.data as NotifPrefs | null) ?? {
            member_id: memberId,
            mode: "immediate",
            on_comment: true,
            on_task: true,
            on_event: true,
            on_poll: true,
            on_chat: true,
          }
        );
        setLoading(false);
      })
      .catch(() => setLoading(false));
  };

  useEffect(() => {
    if (!me) return;
    queueMicrotask(() => load(me));
    const ch = supabase
      .channel("my-notifications")
      .on(
        "postgres_changes",
        {
          event: "*",
          schema: "public",
          table: "notifications",
          filter: `member_id=eq.${me}`,
        },
        () => load(me)
      )
      .subscribe();
    return () => {
      supabase.removeChannel(ch);
    };
  }, [me]);

  const markRead = async (id: string) => {
    await supabase
      .from("notifications")
      .update({ read_at: new Date().toISOString() })
      .eq("id", id);
    load(me);
  };

  const markAllRead = async () => {
    await supabase
      .from("notifications")
      .update({ read_at: new Date().toISOString() })
      .eq("member_id", me)
      .is("read_at", null);
    load(me);
  };

  const savePrefs = async (next: NotifPrefs) => {
    setSaving(true);
    setPrefs(next);
    await supabase
      .from("notification_prefs")
      .upsert({ ...next, updated_at: new Date().toISOString() });
    setSaving(false);
  };

  const unread = items.filter((i) => !i.read_at).length;

  return (
    <main className="max-w-3xl mx-auto p-8 space-y-6">
      <h1 className="text-3xl font-bold">{t("notif.title")}</h1>
      {loading && <p className="text-zinc-500">{t("common.loading")}</p>}

      {/* Préférences */}
      {prefs && (
        <div className="rounded-lg border p-4 space-y-3 dark:border-zinc-800">
          <h2 className="font-semibold">
            {t("notif.prefs")}{" "}
            {saving && <span className="text-xs text-zinc-500">({t("notif.saving")})</span>}
          </h2>
          <div>
            <div className="text-xs font-medium text-zinc-500 mb-1">{t("notif.modeLabel")}</div>
            <div className="flex flex-col gap-1">
              {(["immediate", "hourly", "daily"] as NotifMode[]).map((m) => (
                <label key={m} className="flex items-center gap-2 text-sm">
                  <input
                    type="radio"
                    name="notif-mode"
                    checked={prefs.mode === m}
                    onChange={() => savePrefs({ ...prefs, mode: m })}
                  />
                  {t(`notif.modes.${m}`)}
                </label>
              ))}
            </div>
          </div>
          <div>
            <div className="text-xs font-medium text-zinc-500 mb-1">{t("notif.typesLabel")}</div>
            <div className="flex flex-wrap gap-3">
              {(["comment", "task", "event", "poll", "chat"] as NotifType[]).map((ty) => (
                <label key={ty} className="flex items-center gap-1.5 text-sm">
                  <input
                    type="checkbox"
                    checked={prefs[`on_${ty}` as keyof NotifPrefs] as boolean}
                    onChange={() =>
                      savePrefs({
                        ...prefs,
                        [`on_${ty}`]: !(prefs[`on_${ty}` as keyof NotifPrefs] as boolean),
                      } as NotifPrefs)
                    }
                  />
                  {t(`notif.typeIcons.${ty}`)} {t(`notif.types.${ty}`)}
                </label>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* Boîte de réception */}
      <div className="flex items-center">
        <h2 className="font-semibold">
          {t("notif.inbox")}{" "}
          {unread > 0 && (
            <span className="ml-1 rounded-full bg-blue-600 px-2 py-0.5 text-xs text-white">
              {t("notif.unread", { count: unread })}
            </span>
          )}
        </h2>
        {unread > 0 && (
          <button
            onClick={markAllRead}
            className="ml-auto text-xs text-blue-600 hover:underline"
          >
            {t("common.markAllRead")}
          </button>
        )}
      </div>
      <ul className="space-y-2">
        {items.map((n) => (
          <li
            key={n.id}
            className={`rounded-lg border p-3 dark:border-zinc-800 ${
              n.read_at ? "opacity-60" : "bg-blue-50/50 dark:bg-zinc-900"
            }`}
          >
            <div className="flex items-center gap-2">
              <span>{t(`notif.typeIcons.${n.type}`)}</span>
              {n.link ? (
                <Link href={n.link} className="font-medium text-blue-600 hover:underline">
                  {n.title}
                </Link>
              ) : (
                <span className="font-medium">{n.title}</span>
              )}
              <span className="ml-auto text-xs text-zinc-500">{fmtWhen(n.created_at)}</span>
              {!n.read_at && (
                <button
                  onClick={() => markRead(n.id)}
                  className="text-xs text-blue-600 hover:underline"
                  title={t("common.markRead")}
                >
                  {t("common.markRead")}
                </button>
              )}
            </div>
            {n.body && <p className="mt-1 text-sm text-zinc-500">{n.body}</p>}
          </li>
        ))}
        {!loading && items.length === 0 && (
          <li className="text-zinc-500 text-sm">{t("notif.empty")}</li>
        )}
      </ul>
    </main>
  );
}
