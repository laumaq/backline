// GET /api/paddle/prices → IDs du catalogue actif (sandbox ou live selon
// PADDLE_ENV), pour que le front ne connaisse jamais les IDs en dur.
import { NextResponse } from "next/server";
import { PADDLE_ENV, PADDLE_PRICES } from "@/lib/paddle";

export async function GET() {
  return NextResponse.json({
    env: PADDLE_ENV,
    prices: {
      pro_monthly: PADDLE_PRICES.pro_monthly,
      pro_yearly: PADDLE_PRICES.pro_yearly,
    },
  });
}
