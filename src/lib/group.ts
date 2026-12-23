// Scoping tenant côté front : toutes les requêtes passent par from() /
// groupPayload() pour être automatiquement filtrées par group_id.
// Le groupe courant est résolu par getGroupId() (session Auth -> groupe de
// l'utilisateur, persisté en localStorage) ; sans session, repli sur le
// groupe par défaut (portail historique anon). Côté serveur (routes API),
// utiliser GROUP_ID comme repli et résoudre le groupe via le token Bearer.
import { supabase } from "@/lib/supabase";
import {
  getDefaultGroupId,
  getGroupId,
  setGroupId,
  subscribeGroup,
} from "@/lib/groupId";

export { getGroupId, setGroupId, subscribeGroup };

/** Groupe par défaut (constante) — repli anon / serveur. */
export const GROUP_ID = getDefaultGroupId();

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
 * .eq('group_id', getGroupId()) — résolu à l'appel, pas au chargement du
 * module, pour prendre en compte une connexion en cours de session.
 * Les autres tables (ex. groups) passent telles quelles.
 * Implémenté en Proxy pour préserver tout le chaînage supabase-js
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
            ? (b.eq as (c: string, val: string) => unknown)(
                "group_id",
                getGroupId(),
              )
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
    return data.map((row) => ({
      ...(row as object),
      group_id: getGroupId(),
    })) as T;
  }
  return { ...(data as object), group_id: getGroupId() } as T;
}
