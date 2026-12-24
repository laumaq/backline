// src/app/chat/page.tsx — chat du groupe : canal général ou par morceau.

"use client";

import { from, groupPayload } from "@/lib/group";
import { useEffect, useRef, useState } from "react";
import GLink from "@/components/GLink";
import { loadIdentity, saveIdentity, supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import { useGroup } from "@/lib/groupContext";
import { notify } from "@/lib/notify";
import { Track } from "@/lib/types";

type ChatMessage = {
  id: string;
  channel: string;
  body: string | null;
  track_id: string | null;
  created_at: string;
  author?: { name: string } | null;
};

export default function ChatPage() {
  const { t } = useI18n();
  const { groupId } = useGroup();
  const [tracks, setTracks] = useState<Track[]>([]);
  const [channel, setChannel] = useState<string>("general");
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [input, setInput] = useState("");
  const [sending, setSending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const bottomRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    from("tracks")
      .select("id, title")
      .order("title")
      .then(({ data }) => setTracks((data ?? []) as Track[]));
  }, []);

  useEffect(() => {
    const load = () =>
      from("chat_messages")
        .select(
          "id, channel, body, track_id, created_at, author:members!chat_messages_author_id_fkey(name)"
        )
        .eq("channel", channel)
        .order("created_at", { ascending: true })
        .limit(500)
        .then(({ data }) => setMessages((data ?? []) as unknown as ChatMessage[]));
    load();
    const ch = supabase
      .channel(`chat-${channel}`)
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "chat_messages", filter: `channel=eq.${channel}` },
        () => load()
      )
      .subscribe();
    return () => {
      supabase.removeChannel(ch);
    };
  }, [channel]);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages.length]);

  // Résout le membre auteur : localStorage historique d'abord, sinon session
  // Auth (RLS self-read sur members) — le portail auth-gated ne remplit plus
  // localStorage tout seul. Persiste le résultat pour les pages historiques.
  const resolveMe = async (): Promise<string | null> => {
    const legacy = loadIdentity();
    if (legacy) return legacy;
    const { data } = await supabase.auth.getSession();
    const userId = data.session?.user?.id;
    if (!userId) return null;
    const { data: rows } = await supabase
      .from("members")
      .select("id, group_id")
      .eq("user_id", userId);
    const row = (rows ?? []).find((r) => r.group_id === groupId) ?? rows?.[0];
    if (!row?.id) return null;
    saveIdentity(row.id);
    return row.id as string;
  };

  const send = async () => {
    const body = input.trim();
    if (!body) return;
    setSending(true);
    setError(null);
    const me = await resolveMe();
    if (!me) {
      setError(
        "Membre introuvable pour ce groupe — reconnecte-toi ou vérifie ton rattachement au groupe."
      );
      setSending(false);
      return;
    }
    const { error: ierr } = await from("chat_messages").insert(
      groupPayload("chat_messages", {
        channel,
        author_id: me,
        body,
        track_id: channel.startsWith("track:") ? channel.slice(6) : null,
      })
    );
    if (ierr) {
      setError(ierr.message);
      setSending(false);
      return;
    }
    notify(
      "chat",
      channel.startsWith("track:") ? t("notif.types.comment") : t("chat.general"),
      body.slice(0, 140),
      channel.startsWith("track:") ? `/tracks/${channel.slice(6)}` : "/chat"
    ).catch(() => {});
    setInput("");
    setSending(false);
  };

  return (
    <main className="w-full max-w-5xl mx-auto p-4 sm:p-8 space-y-4 w-full">
      <div className="flex items-center gap-3">
        <h1 className="text-3xl font-bold">{t("chat.title")}</h1>
        <select
          value={channel}
          onChange={(e) => setChannel(e.target.value)}
          className="rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
        >
          <option value="general">{t("chat.general")}</option>
          {tracks.map((t) => (
            <option key={t.id} value={`track:${t.id}`}>
              💬 {t.title}
            </option>
          ))}
        </select>
      </div>

      <div className="space-y-2 rounded-lg border p-4 h-[60vh] overflow-y-auto dark:border-zinc-800">
        {messages.length === 0 && (
          <p className="text-zinc-500">{t("chat.empty")}</p>
        )}
        {messages.map((m) => (
          <div key={m.id} className="text-sm break-words">
            <span className="font-semibold">{m.author?.name ?? "?"}</span>
            <span className="ml-2 text-xs text-zinc-400">
              {new Date(m.created_at).toLocaleString("fr-BE")}
            </span>
            {m.track_id ? (
              <GLink
                href={`/tracks/${m.track_id}`}
                className="ml-2 text-blue-600 hover:underline"
              >
                {m.body}
              </GLink>
            ) : (
              <span className="ml-2">{m.body}</span>
            )}
          </div>
        ))}
        <div ref={bottomRef} />
      </div>

      <div className="flex gap-2">
        <input
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={(e) => e.key === "Enter" && send()}
          placeholder={t("chat.placeholder")}
          className="flex-1 rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
        />
        <button
          onClick={send}
          disabled={sending || !input.trim()}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          {t("chat.send")}
        </button>
      </div>
      {error && <p className="text-sm text-red-500">{error}</p>}
    </main>
  );
}
