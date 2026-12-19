# Paiement — Paddle (merchant of record)

Backline Pro est vendu via **Paddle** (abonnement web). Lemon Squeezy est à
éviter (racheté par Stripe, arrêt annoncé le 31/03/2027). RevenueCat reste
réservé à l'in-app mobile (Play/App Store), comme sur Kindora.

## Secret — ne jamais commiter

- `PADDLE_API_KEY` (clé secrète, `pdl_sdbx_...` en sandbox / `pdl_live_...`
  en live) : uniquement dans `.env.local` (git-ignoré) et dans les secrets
  Supabase (dashboard → Edge Functions → Secrets) pour le webhook.
- Clé publique checkout (`NEXT_PUBLIC_PADDLE_PUBLISHABLE_KEY`) : peut être
  exposée côté front.

## Catalogue (sandbox, créé via API)

| Élément | ID sandbox | Détail |
|---|---|---|
| Produit « Backline Pro » | `pro_01ma6p95txt8bpbdngc5wwegtw` | tax_category `saas`, custom_data `plan=pro` |
| Prix mensuel | `pri_01ma6p9w2fyvd0p6m5xt3jrfra` | 800 centimes = 8,00 € EUR, cycle `month` |
| Prix annuel | `pri_01ma6p9w8fwpkh8mwcpp2wz8wh` | 8000 centimes = 80,00 € EUR, cycle `year` |

À recréer à l'identique dans le compte **live** à la mise en prod.

## Flux

1. Front : Paddle.js + checkout hébergé avec le `price_id` choisi.
2. Webhook Paddle (`subscription.created/updated/canceled`) → edge function
   Supabase `paddle-webhook` (vérifie la signature) → écrit `groups.plan`
   (`free` | `pro`) et `groups.paddle_subscription_id` en base.
3. Source de vérité du plan = la base (écrite par le webhook), jamais le
   client. Le gating est par **groupe** (tenant), pas par membre.

## Test en sandbox

Cartes de test Paddle (ex. `4242 4242 4242 4242`), paiements fictifs.
