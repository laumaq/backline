import { createClient } from "@supabase/supabase-js";

export const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL!,
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!
);

/**
 * Retourne le chemin du fichier dans le bucket "tracks".
 * Gère le cas où file_url contient une URL complète (ancienne donnée)
 * et encode les caractères spéciaux (espaces, accents).
 */
export function trackPath(fileUrl: string): string {
  let p = fileUrl;
  try {
    const url = new URL(fileUrl);
    const parts = url.pathname.split("/");
    p = parts.slice(parts.indexOf("tracks") + 1).join("/");
  } catch {
    // c'est déjà un simple path
  }
  // décode une éventuelle valeur déjà encodée (%20 -> espace)
  try {
    p = decodeURIComponent(p);
  } catch {
    // pas encodé, on garde tel quel
  }
  return p;
}

/** URL publique lisible pour <audio> ou wavesurfer */
export function trackUrl(fileUrl: string): string {
  return supabase.storage.from("tracks").getPublicUrl(trackPath(fileUrl)).data.publicUrl;
}