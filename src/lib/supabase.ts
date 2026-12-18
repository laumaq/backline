import { createClient } from "@supabase/supabase-js";

export const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL!,
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!
);

const SIGNED_URL_TTL = 60 * 60; // 1 h

/**
 * Retourne le chemin du fichier dans le bucket "tracks".
 * Gère le cas où file_url contient une URL complète (ancienne donnée)
 * et décode les caractères spéciaux (espaces, accents).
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
  try {
    p = decodeURIComponent(p);
  } catch {
    // pas encodé, on garde tel quel
  }
  return p;
}

const signedUrlCache = new Map<string, { url: string; expires: number }>();

/**
 * URL signée (valable 1 h) pour lire un fichier du bucket privé "tracks".
 * Met en cache le résultat pour éviter un appel API à chaque render.
 * Repli sur l'URL publique si la signature échoue (bucket encore public).
 */
export async function trackSignedUrl(fileUrl: string): Promise<string> {
  const path = trackPath(fileUrl);
  const cached = signedUrlCache.get(path);
  if (cached && cached.expires > Date.now()) return cached.url;

  const { data, error } = await supabase.storage
    .from("tracks")
    .createSignedUrl(path, SIGNED_URL_TTL);

  if (!error && data?.signedUrl) {
    signedUrlCache.set(path, {
      url: data.signedUrl,
      expires: Date.now() + (SIGNED_URL_TTL - 60) * 1000,
    });
    return data.signedUrl;
  }

  return supabase.storage.from("tracks").getPublicUrl(path).data.publicUrl;
}

/** URL publique (bucket public uniquement) — conservée pour compatibilité. */
export function trackUrl(fileUrl: string): string {
  return supabase.storage.from("tracks").getPublicUrl(trackPath(fileUrl)).data.publicUrl;
}

const IDENTITY_KEY = "backline.identity";

export function loadIdentity(): string {
  if (typeof window === "undefined") return "";
  return window.localStorage.getItem(IDENTITY_KEY) ?? "";
}

const IDENTITY_EVENT = "backline:identity";

export function subscribeIdentity(callback: () => void): () => void {
  if (typeof window === "undefined") return () => {};
  window.addEventListener("storage", callback);
  window.addEventListener(IDENTITY_EVENT, callback);
  return () => {
    window.removeEventListener("storage", callback);
    window.removeEventListener(IDENTITY_EVENT, callback);
  };
}

export function saveIdentity(id: string) {
  if (typeof window === "undefined") return;
  window.localStorage.setItem(IDENTITY_KEY, id);
  window.dispatchEvent(new Event(IDENTITY_EVENT));
}
