// Helpers Paddle (pur, testables) : vérification de la signature des webhooks
// et constantes du catalogue. Les secrets ne vivent que côté serveur.

import { createHmac, timingSafeEqual } from "node:crypto";

/** IDs du catalogue sandbox. */
export const PADDLE_PRICES_SANDBOX = {
  pro_monthly: "pri_01ma6p9w2fyvd0p6m5xt3jrfra",
  pro_yearly: "pri_01ma6p9w8fwpkh8mwcpp2wz8wh",
} as const;

/** IDs du catalogue live (compte Paddle de production). */
export const PADDLE_PRICES_LIVE = {
  pro_monthly: "pri_01ma7c06yaa3v00qv26hg9pcg6", // 800 = 8,00 EUR / mois
  pro_yearly: "pri_01ma7c0740n7h34e01sj7jxcje", // 8000 = 80,00 EUR / an
} as const;

export const PADDLE_PRODUCT_LIVE = "pro_01ma7c023h15ztw93r6ewwgkjf";

export const PADDLE_ENV: "sandbox" | "live" =
  process.env.PADDLE_ENV === "live" ? "live" : "sandbox";

/** Catalogue actif selon PADDLE_ENV. */
export const PADDLE_PRICES =
  PADDLE_ENV === "live" ? PADDLE_PRICES_LIVE : PADDLE_PRICES_SANDBOX;

export const PADDLE_API_BASE =
  PADDLE_ENV === "live"
    ? "https://api.paddle.com"
    : "https://sandbox-api.paddle.com";

/** Clé API secrète selon l'environnement (jamais exposée côté client). */
export function paddleApiKey(): string {
  const key =
    PADDLE_ENV === "live"
      ? process.env.PADDLE_API_KEY_LIVE
      : process.env.PADDLE_API_KEY;
  if (!key) {
    throw new Error(
      PADDLE_ENV === "live"
        ? "PADDLE_API_KEY_LIVE manquant"
        : "PADDLE_API_KEY manquant",
    );
  }
  return key;
}

/**
 * Vérifie l'en-tête Paddle-Signature : "ts=1234,h1=abcdef..."
 * h1 = HMAC-SHA256 hex de "${ts}.${rawBody}" avec le webhook secret.
 */
export function verifyPaddleSignature(
  rawBody: string,
  signatureHeader: string | null,
  secret: string,
  maxAgeSec = 300,
): boolean {
  if (!signatureHeader) return false;
  const parts = Object.fromEntries(
    signatureHeader.split(",").map((kv) => {
      const i = kv.indexOf("=");
      return [kv.slice(0, i), kv.slice(i + 1)];
    }),
  );
  const ts = parts.ts;
  const h1 = parts.h1;
  if (!ts || !h1) return false;
  // anti-replay : le timestamp doit être récent
  const tsNum = Number(ts);
  if (!Number.isFinite(tsNum) || Math.abs(Date.now() / 1000 - tsNum) > maxAgeSec) {
    return false;
  }
  const expected = createHmac("sha256", secret)
    .update(`${ts}.${rawBody}`)
    .digest("hex");
  const a = Buffer.from(h1);
  const b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
}

/** Événements Paddle qui changent l'état d'un abonnement. */
export type PaddleSubscriptionEvent =
  | "subscription.created"
  | "subscription.updated"
  | "subscription.activated"
  | "subscription.canceled"
  | "subscription.past_due";

export function isSubscriptionEvent(
  type: string,
): type is PaddleSubscriptionEvent {
  return (
    type.startsWith("subscription.") &&
    ["created", "updated", "activated", "canceled", "past_due"].includes(
      type.split(".")[1],
    )
  );
}

/** Extrait (group_id, plan, ids Paddle) d'un événement subscription. */
export function parseSubscriptionEvent(body: unknown): {
  groupId: string | null;
  plan: "free" | "pro";
  paddleSubscriptionId: string | null;
  paddleCustomerId: string | null;
  status: string;
} | null {
  const ev = body as {
    event_type?: string;
    data?: {
      id?: string;
      status?: string;
      custom_data?: Record<string, unknown>;
      customer_id?: string;
    };
  };
  if (!ev.data) return null;
  const active =
    ev.data.status === "active" || ev.data.status === "trialing";
  return {
    groupId: (ev.data.custom_data?.group_id as string) ?? null,
    plan: active ? "pro" : "free",
    paddleSubscriptionId: ev.data.id ?? null,
    paddleCustomerId: ev.data.customer_id ?? null,
    status: ev.data.status ?? "",
  };
}
