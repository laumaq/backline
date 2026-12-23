// Scoping tenant côté front : toutes les requêtes passent par from() /
// groupPayload() pour être automatiquement filtrées par group_id.
// Le portail historique (anon) utilise le groupe par défaut ; l'app cloud
// (auth) filtrera par le groupe de l'utilisateur via la même constante
// (NEXT_PUBLIC_GROUP_ID ou groupe par défaut).
import { supabase } from "@/lib/supabase";
import { TABLES_WITH_GROUP, stampGroupId, setActiveGroup as _setActiveGroup, currentGroupId as _currentGroupId } from "@/lib/groupStamp";

export const GROUP_ID =
  process.env.NEXT_PUBLIC_GROUP_ID ?? "00000000-0000-0000-0000-000000000001";

// Groupe actif (segment [groupId] de l'URL), géré dans groupStamp.ts (pur) :
// setActiveGroup() est appelé par le layout /[groupId] ; currentGroupId()
// retombe sur GROUP_ID (env) hors contexte groupe.
export const setActiveGroup = _setActiveGroup;
export function currentGroupId(): string {
  return _currentGroupId(GROUP_ID);
}

// Ré-exporté pour compatibilité (la liste vit dans groupStamp.ts, module pur).
export { TABLES_WITH_GROUP };

/**
 * from() scopé : sur les tables qui portent un group_id, chaque requête
 * (select/insert/update/upsert/delete) est automatiquement chaînée avec
 * .eq('group_id', GROUP_ID), et les payloads d'insert/upsert sont stampés
 * avec group_id (voir stampGroupId). Les autres tables (ex. groups, forum_*)
 * passent telles quelles. Implémenté en Proxy pour préserver tout le
 * chaînage supabase-js (.eq n'existe qu'après select/insert/... sur cette
 * version).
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
          const stamped =
            prop === "insert" || prop === "upsert"
              ? [stampGroupId(args[0], currentGroupId()), ...args.slice(1)]
              : args;
          const b = (v as (...a: unknown[]) => Record<string, unknown>).apply(
            target,
            stamped,
          );
          return b && typeof b.eq === "function"
            ? (b.eq as (c: string, val: string) => unknown)("group_id", currentGroupId())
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
    return data.map((row) => ({ ...(row as object), group_id: currentGroupId() })) as T;
  }
  return { ...(data as object), group_id: currentGroupId() } as T;
}
