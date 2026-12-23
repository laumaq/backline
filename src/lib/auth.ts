// Synchro session Supabase Auth -> groupe courant + identité membre.
// Côté client uniquement : lit la session supabase-js, appelle /api/my-group
// avec le token, puis persiste group_id et member_id en localStorage pour
// que from() et loadIdentity() soient scopés dès le rendu suivant.
import { supabase, saveIdentity } from "@/lib/supabase";
import { setGroupId } from "@/lib/group";

export type MyGroup = {
  group_id: string;
  member_id: string;
  member_name?: string;
};

/** Résout le groupe/membre de la session courante et les persiste. */
export async function syncSessionToGroup(): Promise<MyGroup | null> {
  const { data } = await supabase.auth.getSession();
  const token = data.session?.access_token;
  if (!token) return null;
  const res = await fetch("/api/my-group", {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!res.ok) return null;
  const out = (await res.json()) as MyGroup;
  if (!out.group_id) return null;
  setGroupId(out.group_id);
  if (out.member_id) saveIdentity(out.member_id);
  return out;
}

/** Déconnexion + retour au mode invité (groupe par défaut, identité vide). */
export async function signOutAndReset(): Promise<void> {
  await supabase.auth.signOut();
  setGroupId(null);
  saveIdentity("");
}
