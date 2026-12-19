// Fan-out DB des notifications : lit membres + préférences, applique la
// logique pure de notifications.ts et insère les lignes.

import { from, groupPayload } from "@/lib/group";
import { loadIdentity } from "./supabase";
import {
  buildNotifications,
  type NotifType,
  type PrefsLike,
} from "./notifications";

/**
 * Crée les notifications d'un événement. `only` restreint les destinataires
 * (ex. l'assigné d'une tâche) ; sinon tous les membres (moins l'auteur).
 */
export const notify = async (
  type: NotifType,
  title: string,
  body: string | null,
  link: string | null,
  only?: string[]
): Promise<void> => {
  const me = loadIdentity();
  const { data: members } = await from("members").select("id");
  if (!members || members.length === 0) return;
  const wanted = only
    ? only.filter((id) => id !== me)
    : (members.map((m) => m.id as string) as string[]);
  if (wanted.length === 0) return;
  const { data: prefs } = await from("notification_prefs")
    .select("member_id, on_comment, on_task, on_event, on_poll, on_chat")
    .in("member_id", wanted);
  const prefsByMember = new Map(
    (prefs ?? []).map((p) => [p.member_id as string, p as unknown as PrefsLike])
  );
  const rows = buildNotifications(
    wanted.map((id) => ({ id, prefs: prefsByMember.get(id) ?? null })),
    type,
    me || null,
    () => ({ title, body, link })
  );
  if (rows.length > 0) {
    await from("notifications").insert(groupPayload("notifications", rows) as typeof rows);
  }
};
