// Webhook Paddle → met à jour groups.plan (source de vérité = la base,
// écrite ici côté serveur, jamais par le client).
// Secret : PADDLE_WEBHOOK_SECRET (dashboard Paddle → Notifications).
import { NextRequest, NextResponse } from "next/server";
import { verifyPaddleSignature, parseSubscriptionEvent, isSubscriptionEvent } from "@/lib/paddle";
import { clientKey, rateLimit } from "@/lib/ratelimit";
import { supabaseAdmin } from "@/lib/supabaseServer";

export async function POST(req: NextRequest) {
  if (!rateLimit("webhook:" + clientKey(req), 60, 60_000)) {
    return NextResponse.json({ error: "trop de requêtes" }, { status: 429 });
  }

  const secret = process.env.PADDLE_WEBHOOK_SECRET;
  if (!secret) return NextResponse.json({ error: "webhook non configuré" }, { status: 500 });

  const raw = await req.text();
  if (!verifyPaddleSignature(raw, req.headers.get("paddle-signature"), secret)) {
    return NextResponse.json({ error: "signature invalide" }, { status: 401 });
  }

  const body = JSON.parse(raw);
  if (!isSubscriptionEvent(body?.event_type ?? "")) {
    return NextResponse.json({ received: true, ignored: body?.event_type });
  }

  const sub = parseSubscriptionEvent(body);
  if (!sub?.groupId) {
    return NextResponse.json({ error: "group_id manquant dans custom_data" }, { status: 400 });
  }

  // Un groupe en Pro offert (fondateur/testeur) ne repasse jamais en free
  // via un événement Paddle.
  const { data: group } = await supabaseAdmin()
    .from("groups")
    .select("complimentary_pro")
    .eq("id", sub.groupId)
    .single();
  if (group?.complimentary_pro && sub.plan === "free") {
    return NextResponse.json({ received: true, group: sub.groupId, plan: "pro (offert)" });
  }

  const { error } = await supabaseAdmin()
    .from("groups")
    .update({
      plan: sub.plan,
      paddle_subscription_id: sub.paddleSubscriptionId,
      paddle_customer_id: sub.paddleCustomerId,
    })
    .eq("id", sub.groupId);
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  return NextResponse.json({ received: true, group: sub.groupId, plan: sub.plan });
}
