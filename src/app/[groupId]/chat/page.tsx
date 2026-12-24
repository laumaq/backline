// src/app/chat/page.tsx — chat du groupe : canal général ou par morceau.

"use client";

import { from, groupPayload } from "@/lib/group";
import { useCallback, useEffect, useRef, useState } from "react";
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
  author_id: string | null;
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
  const [me, setMe] = useState<string | null>(null);
  const bottomRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    from("tracks")
      .select("id, title")
      .order("title")
      .then(({ data }) => setTracks((data ?? []) as Track[]));
  }, []);

  const loadMessages = useCallback(
    () =>
      from("chat_messages")
        .select(
          "id, channel, body, track_id, author_id, created_at, author:members!chat_messages_author_id_fkey(name)"
        )
        .eq("channel", channel)
        .order("created_at", { ascending: true })
        .limit(500)
        .then(({ data }) => setMessages((data ?? []) as unknown as ChatMessage[])),
    [channel]
  );

  useEffect(() => {
    loadMessages();
    // Realtime : nécessite chat_messages dans la publication supabase_realtime
    // (bloc idempotent dans supabase/schema.sql) — sans quoi rien n'arrive.
    const ch = supabase
      .channel(`chat-${channel}`)
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "chat_messages", filter: `channel=eq.${channel}` },
        () => loadMessages()
      )
      .subscribe();
    return () => {
      supabase.removeChannel(ch);
    };
  }, [channel, loadMessages]);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages.length]);

  // Résout le membre auteur : localStorage historique d'abord, sinon session
  // Auth (RLS self-read sur members) — le portail auth-gated ne remplit plus
  // localStorage tout seul. Persiste le résultat pour les pages historiques.
  const resolveMe = useCallback(async (): Promise<string | null> => {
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
  }, [groupId]);

  // Identité pour le rendu des bulles (moi vs les autres) dès le montage.
  useEffect(() => {
    let cancelled = false;
    resolveMe().then((id) => {
      if (!cancelled) setMe(id);
    });
    return () => {
      cancelled = true;
    };
  }, [resolveMe]);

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
    setMe(me);
    setInput("");
    setSending(false);
    // Rafraîchit aussitôt : l'expéditeur voit son message même si le
    // realtime n'est pas (encore) en place côté base.
    loadMessages();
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
        {messages.map((m) => {
          const mine = me != null && m.author_id === me;
          return (
            <div key={m.id} className={`flex ${mine ? "justify-end" : "justify-start"}`}>
              <div
                className={
                  mine
                    ? "max-w-[80%] rounded-2xl rounded-br-sm px-3 py-2 text-sm text-[#0d0b09] bg-[linear-gradient(135deg,#ffb224,#ff8a3d)]"
                    : "max-w-[80%] rounded-2xl rounded-bl-sm border border-[#ffb224] bg-black px-3 py-2 text-sm text-[#f4efe7]"
                }
              >
                {!mine && (
                  <p className="mb-0.5 text-xs font-semibold text-[#ffb224]">
                    {m.author?.name ?? "?"}
                  </p>
                )}
                {m.track_id ? (
                  <GLink
                    href={`/tracks/${m.track_id}`}
                    className={`break-words underline ${mine ? "text-[#0d0b09]" : "text-[#ffb224]"}`}
                  >
                    {m.body}
                  </GLink>
                ) : (
                  <p className="break-words whitespace-pre-wrap">{m.body}</p>
                )}
                <p
                  className={`mt-1 text-[10px] ${mine ? "text-[#0d0b09]/70" : "text-[#f4efe7]/50"}`}
                >
                  {new Date(m.created_at).toLocaleString("fr-BE")}
                </p>
              </div>
            </div>
          );
        })}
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
