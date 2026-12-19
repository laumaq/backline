// Logique pure des notifications : filtrage selon les préférences (mode +
// types) et fan-out vers les membres concernés. Testée (tests/notifications.test.ts).
// Le fan-out DB (notify) vit dans src/lib/notify.ts pour garder ce fichier
// importable hors navigateur (tests Node).

export type NotifType = "comment" | "task" | "event" | "poll" | "chat";

export type NotifMode = "immediate" | "hourly" | "daily";

export const NOTIF_MODE_LABELS: Record<NotifMode, string> = {
  immediate: "Lourd — immédiat (push/email)",
  hourly: "Moyen — récap horaire",
  daily: "Léger — récap quotidien",
};

export const NOTIF_TYPE_LABELS: Record<NotifType, string> = {
  comment: "Commentaires",
  task: "Tâches",
  event: "Agenda (répètes/concerts)",
  poll: "Sondages de dispo",
  chat: "Chat",
};

export type PrefsLike = {
  on_comment: boolean;
  on_task: boolean;
  on_event: boolean;
  on_poll: boolean;
  on_chat: boolean;
};

const prefKey = (type: NotifType): keyof PrefsLike =>
  (`on_${type}`) as keyof PrefsLike;

/** Un membre veut-il recevoir ce type de notification ? */
export const shouldNotify = (prefs: PrefsLike | null | undefined, type: NotifType): boolean =>
  prefs ? prefs[prefKey(type)] : true; // sans prefs enregistrées : tout recevoir

export type NotifRow = {
  member_id: string;
  type: NotifType;
  title: string;
  body: string | null;
  link: string | null;
  actor_id: string | null;
};

/**
 * Construit les lignes de notification pour une liste de membres :
 * l'auteur de l'action est exclu, les membres ayant désactivé le type aussi.
 */
export const buildNotifications = (
  members: { id: string; prefs: PrefsLike | null }[],
  type: NotifType,
  actorId: string | null,
  make: (memberId: string) => Omit<NotifRow, "member_id" | "type" | "actor_id">
): NotifRow[] => {
  const rows: NotifRow[] = [];
  for (const m of members) {
    if (actorId && m.id === actorId) continue;
    if (!shouldNotify(m.prefs, type)) continue;
    rows.push({ ...make(m.id), member_id: m.id, type, actor_id: actorId });
  }
  return rows;
};
