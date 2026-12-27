// Scoping tenant — partie pure (aucune dépendance), testable sous node.
// Le reste (constante GROUP_ID, proxy from()) vit dans group.ts.

/** Tables qui portent un group_id (voir supabase/tenants.sql + community.sql). */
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
  "scores",
  "finances",
]);

/**
 * Ajoute group_id à un payload d'insert/upsert (objet ou tableau de lignes)
 * si le payload n'en porte pas déjà un (une valeur explicite, y compris
 * null, est préservée). Appliqué par from() sur les tables de
 * TABLES_WITH_GROUP : ainsi aucun insert ne peut partir sans group_id,
 * même si l'appelant oublie groupPayload().
 */
export function stampGroupId(payload: unknown, groupId: string): unknown {
  const stamp = (row: unknown): unknown => {
    if (row && typeof row === "object" && !Array.isArray(row)) {
      const r = row as Record<string, unknown>;
      return r.group_id === undefined ? { ...r, group_id: groupId } : r;
    }
    return row;
  };
  return Array.isArray(payload) ? payload.map(stamp) : stamp(payload);
}

// ---------------------------------------------------------------------------
// Groupe actif côté front (segment [groupId] de l'URL). setActiveGroup() est
// appelé par le layout /[groupId] ; currentGroupId() retombe sur
// FALLBACK_GROUP_ID hors contexte groupe (portail historique / env).
// ---------------------------------------------------------------------------

export const FALLBACK_GROUP_ID = "00000000-0000-0000-0000-000000000001";

let activeGroup: string | null = null;

export function setActiveGroup(groupId: string | null): void {
  activeGroup = groupId;
}

export function currentGroupId(fallback: string = FALLBACK_GROUP_ID): string {
  return activeGroup ?? fallback;
}

/** Construit un chemin scopé : gpath("/tracks") -> "/<groupId>/tracks". */
export function gpath(groupId: string | null, p: string): string {
  if (!groupId) return p;
  return `/${groupId}${p.startsWith("/") ? p : `/${p}`}`;
}
