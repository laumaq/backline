// Formulaire de création de groupe + aide « compte non lié » (partagés
// entre /groups et /groups/new).
"use client";

import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";

export function NotLinkedHelp({ userId }: { userId: string }) {
  const { t } = useI18n();
  return (
    <div className="mt-10 rounded-xl border border-amber-300 bg-amber-50 dark:bg-amber-950/40 dark:border-amber-800 p-4 text-sm">
      <p className="font-semibold mb-1">{t("groups.notLinkedTitle")}</p>
      <p className="text-zinc-700 dark:text-zinc-300 mb-2">
        {t("groups.notLinkedBody")}
      </p>
      <p className="text-xs text-zinc-500 mb-1">
        {t("groups.yourUid")}
      </p>
      <code className="block text-xs bg-white dark:bg-zinc-900 border rounded px-2 py-1 mb-2 select-all dark:border-zinc-700">
        {userId}
      </code>
      <p className="text-xs text-zinc-500">{t("groups.adminHint")}</p>
    </div>
  );
}

/** Formulaire de création de groupe (pleine page ou carte). */
export function CreateGroupForm({
  fullPage = false,
  memberMissing = false,
  userId = "",
}: {
  fullPage?: boolean;
  memberMissing?: boolean;
  userId?: string;
}) {
  const { t } = useI18n();
  const router = useRouter();
  const [name, setName] = useState("");
  const [memberName, setMemberName] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async () => {
    setBusy(true);
    setError(null);
    try {
      const { data: s } = await supabase.auth.getSession();
      if (!s.session) throw new Error("session expirée");
      const res = await fetch("/api/groups", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${s.session.access_token}`,
        },
        body: JSON.stringify({ name, member_name: memberName }),
      });
      const out = await res.json();
      if (!res.ok) throw new Error(out.error ?? "erreur");
      router.push(`/${out.group_id}`);
    } catch (e) {
      setError(e instanceof Error ? e.message : "erreur");
      setBusy(false);
    }
  };

  return (
    <div
      className={
        fullPage
          ? "max-w-md mx-auto rounded-2xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 p-6 space-y-3"
          : "space-y-3"
      }
    >
      {fullPage && (
        <>
          <p className="text-sm text-zinc-500">{t("groups.empty")}</p>
          <h2 className="text-xl font-semibold">{t("groups.createTitle")}</h2>
          <p className="text-sm text-zinc-500">{t("groups.createSub")}</p>
        </>
      )}
      <input
        className="w-full rounded-lg border px-3 py-2 bg-transparent dark:border-zinc-700"
        placeholder={t("groups.namePh")}
        value={name}
        onChange={(e) => setName(e.target.value)}
      />
      {memberMissing && (
        <input
          className="w-full rounded-lg border px-3 py-2 bg-transparent dark:border-zinc-700"
          placeholder={t("groups.memberPh")}
          value={memberName}
          onChange={(e) => setMemberName(e.target.value)}
        />
      )}
      {error && <p className="text-sm text-red-600">{error}</p>}
      <div className="flex gap-2">
        <button
          onClick={submit}
          disabled={busy || !name.trim()}
          className="rounded-lg bg-blue-600 px-4 py-2 text-sm text-white hover:bg-blue-700 disabled:opacity-50"
        >
          {busy ? t("auth.loading") : t("groups.submit")}
        </button>
        {!fullPage && (
          <Link
            href="/groups"
            className="rounded-lg border px-4 py-2 text-sm dark:border-zinc-700"
          >
            {t("groups.cancel")}
          </Link>
        )}
      </div>
      {fullPage && memberMissing && <NotLinkedHelp userId={userId} />}
    </div>
  );
}
