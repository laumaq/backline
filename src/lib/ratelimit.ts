// Rate limiting léger en mémoire (Map), suffisant pour une instance Next
// self-hostée. Pour du multi-instance, brancher Redis/Upstash plus tard.

type Bucket = { hits: number[] };
const buckets = new Map<string, Bucket>();

// nettoyage périodique des vieilles entrées (évite que la Map grossisse)
let lastSweep = 0;
function sweep(now: number) {
  if (now - lastSweep < 60_000) return;
  lastSweep = now;
  for (const [k, b] of buckets) {
    b.hits = b.hits.filter((t) => now - t < 10 * 60_000);
    if (b.hits.length === 0) buckets.delete(k);
  }
}

/**
 * Retourne true si la requête est autorisée, false si la limite est atteinte.
 * key = identifiant (ip, user, etc.), max = requêtes max par windowMs.
 */
export function rateLimit(key: string, max: number, windowMs: number): boolean {
  const now = Date.now();
  sweep(now);
  let b = buckets.get(key);
  if (!b) {
    b = { hits: [] };
    buckets.set(key, b);
  }
  b.hits = b.hits.filter((t) => now - t < windowMs);
  if (b.hits.length >= max) return false;
  b.hits.push(now);
  return true;
}

/** Clé de rate limit côté serveur : IP (x-forwarded-for) ou token si présent. */
export function clientKey(req: { headers: Headers; ip?: string }): string {
  const fwd = req.headers.get("x-forwarded-for");
  const ip = fwd?.split(",")[0]?.trim() || req.ip || "unknown";
  return ip;
}
