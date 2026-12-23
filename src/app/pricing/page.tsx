// Page /pricing — offres cloud Backline. Le checkout passe par Paddle
// (merchant of record) via /api/paddle/checkout. Les price_id viennent du
// serveur (/api/paddle/prices) selon PADDLE_ENV (sandbox/live).
"use client";

import { useEffect, useState } from "react";
import { useI18n } from "@/lib/i18n";
import { getGroupId } from "@/lib/group";

const PLANS = [
  {
    id: "free",
    name: "Gratuit",
    price: "0 €",
    features: ["1 groupe", "5 membres", "20 morceaux", "1 Go de stockage", "Setlists, planning, chat"],
  },
  {
    id: "pro",
    name: "Pro",
    price: "8 €/mois",
    alt: "ou 80 €/an (2 mois offerts)",
    features: [
      "Membres illimités",
      "20 Go de stockage",
      "Export PDF des setlists",
      "Rappels push",
      "Support prioritaire",
    ],
  },
] as const;

type Prices = { env: string; prices: { pro_monthly: string; pro_yearly: string } };

export default function PricingPage() {
  useI18n();
  const [prices, setPrices] = useState<Prices | null>(null);
  const [loading, setLoading] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    fetch("/api/paddle/prices")
      .then((r) => r.json())
      .then(setPrices)
      .catch(() => setError("Catalogue indisponible"));
  }, []);

  const checkout = async (priceId: string) => {
    setLoading(priceId);
    setError(null);
    try {
      const res = await fetch("/api/paddle/checkout", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ group_id: getGroupId(), price_id: priceId }),
      });
      const data = await res.json();
      if (!res.ok || !data.checkout_url) throw new Error(data.error ?? "checkout indisponible");
      // eslint-disable-next-line react-hooks/immutability
      window.location.href = data.checkout_url;
    } catch (e) {
      setError(e instanceof Error ? e.message : "Erreur");
      setLoading(null);
    }
  };

  return (
    <main className="max-w-3xl mx-auto px-8 py-10">
      <h1 className="text-2xl font-semibold mb-2">Backline Cloud</h1>
      <p className="text-zinc-600 dark:text-zinc-400 mb-8">
        Hébergement clé en main pour ton groupe. Sans carte bancaire pour commencer.
        {prices && (
          <span className="ml-2 text-xs text-zinc-400">
            (environnement Paddle : {prices.env})
          </span>
        )}
      </p>
      <div className="grid sm:grid-cols-2 gap-4">
        {PLANS.map((p) => (
          <div key={p.id} className="rounded-xl border p-6 bg-white dark:bg-zinc-950">
            <h2 className="text-lg font-semibold">{p.name}</h2>
            <p className="text-3xl font-bold my-2">{p.price}</p>
            {"alt" in p && <p className="text-sm text-zinc-500 mb-2">{p.alt}</p>}
            <ul className="text-sm space-y-1 my-4">
              {p.features.map((f) => (
                <li key={f}>— {f}</li>
              ))}
            </ul>
            {p.id === "free" ? (
              <span className="text-sm text-zinc-500">Offre active par défaut</span>
            ) : (
              <div className="flex flex-col gap-2">
                <button
                  disabled={loading !== null || !prices}
                  onClick={() => prices && checkout(prices.prices.pro_monthly)}
                  className="rounded bg-blue-600 px-3 py-2 text-sm text-white hover:bg-blue-700 disabled:opacity-50"
                >
                  {loading === prices?.prices.pro_monthly ? "…" : "Passer en Pro (mensuel)"}
                </button>
                <button
                  disabled={loading !== null || !prices}
                  onClick={() => prices && checkout(prices.prices.pro_yearly)}
                  className="rounded border px-3 py-2 text-sm hover:bg-zinc-100 dark:hover:bg-zinc-900 disabled:opacity-50"
                >
                  {loading === prices?.prices.pro_yearly ? "…" : "Passer en Pro (annuel)"}
                </button>
              </div>
            )}
          </div>
        ))}
      </div>
      {error && <p className="mt-4 text-sm text-red-600">{error}</p>}
    </main>
  );
}
