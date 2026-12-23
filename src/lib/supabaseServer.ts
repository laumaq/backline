// Client Supabase côté serveur UNIQUEMENT (service role — ne jamais
// importer dans un composant client).
import { createClient } from "@supabase/supabase-js";

export function supabaseAdmin() {
  const url = process.env.SUPABASE_URL ?? process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) throw new Error("SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY requis côté serveur");
  return createClient(url, key, { auth: { persistSession: false } });
}

/**
 * Client Supabase côté serveur avec le token de l'utilisateur appelant :
 * les policies RLS « authenticated » s'appliquent (self read/insert…).
 * À préférer au service role pour les routes "mes données" (/api/my-groups,
 * /api/groups) : fonctionne sans SUPABASE_SERVICE_ROLE_KEY.
 */
export function supabaseUser(token: string) {
  const url = process.env.SUPABASE_URL ?? process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key =
    process.env.SUPABASE_ANON_KEY ?? process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) throw new Error("SUPABASE_URL / ANON_KEY requis côté serveur");
  return createClient(url, key, {
    auth: { persistSession: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
}
