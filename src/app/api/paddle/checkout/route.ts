// Crée un checkout Paddle (hébergé) pour passer un groupe en Pro.
// Body: { group_id, price_id }  →  réponse: { checkout_url }
import { NextRequest, NextResponse } from "next/server";
import { PADDLE_API_BASE, PADDLE_PRICES, paddleApiKey } from "@/lib/paddle";
import { supabaseAdmin } from "@/lib/supabaseServer";
import { clientKey, rateLimit } from "@/lib/ratelimit";

export async function POST(req: NextRequest) {
  if (!rateLimit("checkout:" + clientKey(req), 10, 60_000)) {
    return NextResponse.json({ error: "trop de requêtes" }, { status: 429 });
  }

  let apiKey: string;
  try {
    apiKey = paddleApiKey();
  } catch {
    return NextResponse.json({ error: "paiement non configuré" }, { status: 500 });
  }

  const { group_id, price_id } = (await req.json()) as {
    group_id?: string;
    price_id?: string;
  };
  const priceId = price_id ?? PADDLE_PRICES.pro_monthly;
  const validPrices: string[] = [PADDLE_PRICES.pro_monthly, PADDLE_PRICES.pro_yearly];
  if (!group_id || !validPrices.includes(priceId)) {
    return NextResponse.json({ error: "group_id ou price_id invalide" }, { status: 400 });
  }

  // vérifie que le groupe existe
  const { data: group, error: gerr } = await supabaseAdmin()
    .from("groups")
    .select("id, name")
    .eq("id", group_id)
    .single();
  if (gerr || !group) return NextResponse.json({ error: "groupe introuvable" }, { status: 404 });

  const res = await fetch(`${PADDLE_API_BASE}/transactions`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      items: [{ price_id: priceId, quantity: 1 }],
      customer_id: undefined,
      custom_data: { group_id },
      checkout: { enabled: true },
    }),
  });
  const data = await res.json();
  if (!res.ok) return NextResponse.json({ error: data }, { status: 502 });

  return NextResponse.json({ checkout_url: data.data.checkout?.url });
}
