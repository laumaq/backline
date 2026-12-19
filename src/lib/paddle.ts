// Helpers Paddle (pur, testables) : vérification de la signature des webhooks
// et constantes du catalogue. Les secrets ne vivent que côté serveur.

import { createHmac, timingSafeEqual } from "node:crypto";

/** IDs du catalogue (sandbox pour l'instant — à recréer en live). */
export const PADDLE_PRICES = {
  pro_monthly: "pri_01ma6p9w2fyvd0p6m5xt3jrfra",
  pro_yearly: "pri_01ma6p9w8fwpkh8mwcpp2wz8wh",
} as const;

export const PADDLE_API_BASE =
  process.env.PADDLE_ENV === "live"
    ? "https://api.paddle.com"
    : "https://sandbox-api.paddle.com";

/**
 * Vérifie l'en-tête Paddle-Signature : "ts=1234,h1=abcdef..."
 * h1 = HMAC-SHA256 hex de "${ts}.${rawBody}" avec le webhook secret.
 */
export function verifyPaddleSignature(
  rawBody: string,
  signatureHeader: string | null,
  secret: string,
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
