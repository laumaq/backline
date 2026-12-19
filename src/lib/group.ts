// Scoping tenant côté front : toutes les requêtes passent par from() /
// groupPayload() pour être automatiquement filtrées par group_id.
// Le portail historique (anon) utilise le groupe par défaut ; l'app cloud
// (auth) filtrera par le groupe de l'utilisateur via la même constante
// (NEXT_PUBLIC_GROUP_ID ou groupe par défaut).
import { supabase } from "@/lib/supabase";

export const GROUP_ID =
  process.env.NEXT_PUBLIC_GROUP_ID ?? "00000000-0000-0000-0000-000000000001";

/** Tables qui portent un group_id (voir supabase/tenants.sql). */
export const TABLES_WITH_GROUP = new Set([
  "members",
  "comment_types",
  "tracks",
  "comments",
  "comment_types_junction",
  "comment_recipients_junction",
  "setlists",
  "setlist_items",
  "tasks",
  "rehearsals",
  "events",
  "rehearsal_attendees",
  "event_attendees",
  "chat_messages",
  "chat_reads",
  "mix_projects",
  "mix_tracks",
  "mix_clips",
  "mix_automation",
  "mix_fx",
  "availability_polls",
  "poll_votes",
  "notification_prefs",
  "notifications",
  "partitions",
]);

/**
 * from() scopé : sur les tables qui portent un group_id, chaque requête
 * (select/insert/update/upsert/delete) est automatiquement chaînée avec
 * .eq('group_id', GROUP_ID). Les autres tables (ex. groups) passent telles
 * quelles. Implémenté en Proxy pour préserver tout le chaînage supabase-js
 * (.eq n'existe qu'après select/insert/... sur cette version).
 */
type FromResult = ReturnType<typeof supabase.from>;

export function from(table: string): FromResult {
  const q = supabase.from(table) as unknown as Record<string, unknown>;
  if (!TABLES_WITH_GROUP.has(table)) return q as unknown as FromResult;
  return new Proxy(q, {
    get(target, prop) {
      const v = target[prop as string];
      if (typeof v !== "function") return v;
      if (
        ["select", "insert", "update", "upsert", "delete"].includes(
          prop as string,
        )
      ) {
        return (...args: unknown[]) => {
          const b = (v as (...a: unknown[]) => Record<string, unknown>).apply(
            target,
            args,
          );
          return b && typeof b.eq === "function"
            ? (b.eq as (c: string, val: string) => unknown)("group_id", GROUP_ID)
            : b;
        };
      }
      return (v as (...a: unknown[]) => unknown).bind(target);
    },
  }) as unknown as FromResult;
}

/**
 * Ajoute group_id à un payload d'insert (objet ou tableau de lignes).
 * No-op pour les tables sans group_id.
 */
export function groupPayload<T>(table: string, data: T): T {
  if (!TABLES_WITH_GROUP.has(table)) return data;
  if (Array.isArray(data)) {
    return data.map((row) => ({ ...(row as object), group_id: GROUP_ID })) as T;
  }
  return { ...(data as object), group_id: GROUP_ID } as T;
}
