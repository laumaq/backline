// Résolution du groupe courant (tenant) côté client.
// Le groupe est persistant en localStorage ("backline.group_id") pour que
// les requêtes soient scopées dès le premier rendu, même avant la synchro
// de session. Sans session (portail historique / anon), on retombe sur le
// groupe par défaut. Module sans dépendances : testable sous node.

const DEFAULT_GROUP_ID =
  process.env.NEXT_PUBLIC_GROUP_ID ?? "00000000-0000-0000-0000-000000000001";

const GROUP_KEY = "backline.group_id";
const GROUP_EVENT = "backline:group";

let override: string | null = null;

/** Groupe par défaut (portail historique / anon, repli serveur). */
export function getDefaultGroupId(): string {
  return DEFAULT_GROUP_ID;
}

/** Groupe courant : localStorage d'abord, sinon override, sinon défaut. */
export function getGroupId(): string {
  if (typeof window !== "undefined") {
    const saved = window.localStorage.getItem(GROUP_KEY);
    if (saved) return saved;
  }
  return override ?? DEFAULT_GROUP_ID;
}

/** Fixe le groupe courant (null = retour au groupe par défaut). */
export function setGroupId(id: string | null): void {
  override = id;
  if (typeof window === "undefined") return;
  if (id) window.localStorage.setItem(GROUP_KEY, id);
  else window.localStorage.removeItem(GROUP_KEY);
  window.dispatchEvent(new Event(GROUP_EVENT));
}

/** Abonnement aux changements de groupe (même onglet + autres onglets). */
export function subscribeGroup(callback: () => void): () => void {
  if (typeof window === "undefined") return () => {};
  window.addEventListener("storage", callback);
  window.addEventListener(GROUP_EVENT, callback);
  return () => {
    window.removeEventListener("storage", callback);
    window.removeEventListener(GROUP_EVENT, callback);
  };
}
