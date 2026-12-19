# Paiement — Paddle (merchant of record)

Backline Pro est vendu via **Paddle** (abonnement web). Lemon Squeezy est à
éviter (racheté par Stripe, arrêt annoncé le 31/03/2027). RevenueCat reste
réservé à l'in-app mobile (Play/App Store), comme sur Kindora.

## Secret — ne jamais commiter

- `PADDLE_API_KEY` (sandbox, `pdl_sdbx_...`) et `PADDLE_API_KEY_LIVE`
  (production, `pdl_live_...`) : uniquement dans `.env.local` (git-ignoré)
  et dans les secrets du serveur de prod. `PADDLE_ENV=live` sélectionne la
  clé live + le catalogue live. **Ne jamais coller une clé dans un chat,
  un ticket ou un commit** — si c'est arrivé, la révoquer immédiatement
  (dashboard Paddle → Developer → API keys → Revoke) et en regénérer une.
- Clé publique checkout (`NEXT_PUBLIC_PADDLE_PUBLISHABLE_KEY`) : peut être
  exposée côté front.

## Catalogue

| Élément | ID sandbox | ID live | Détail |
|---|---|---|---|
| Produit « Backline Pro » | `pro_01ma6p95txt8bpbdngc5wwegtw` | `pro_01ma7c023h15ztw93r6ewwgkjf` | custom_data `plan=pro` |
| Prix mensuel | `pri_01ma6p9w2fyvd0p6m5xt3jrfra` | `pri_01ma7c06yaa3v00qv26hg9pcg6` | 800 centimes = 8,00 € EUR, cycle `month` |
| Prix annuel | `pri_01ma6p9w8fwpkh8mwcpp2wz8wh` | `pri_01ma7c0740n7h34e01sj7jxcje` | 8000 centimes = 80,00 € EUR, cycle `year` |

Les IDs actifs sont choisis selon `PADDLE_ENV` dans `src/lib/paddle.ts`.

## Accès Pro offert (fondateur, testeurs)

Un groupe en `plan = 'pro'` **sans** abonnement Paddle est un Pro offert :
`update groups set plan = 'pro', complimentary_pro = true where id = '...';`

- Jamais purgé par la vidange (réservée aux groupes `free` inactifs 12 mois).
- Le webhook Paddle ne doit pas repasser ces groupes en `free` : un
  `subscription.canceled` ne s'applique que si `complimentary_pro = false`
  (à vérifier côté edge function quand elle passera en prod).
- Le groupe historique par défaut (`00000000-...-0001`) est déjà en `pro`.

## Flux

1. Front : Paddle.js + checkout hébergé avec le `price_id` choisi.
2. Webhook Paddle (`subscription.created/updated/canceled`) → edge function
   Supabase `paddle-webhook` (vérifie la signature) → écrit `groups.plan`
   (`free` | `pro`) et `groups.paddle_subscription_id` en base.
3. Source de vérité du plan = la base (écrite par le webhook), jamais le
   client. Le gating est par **groupe** (tenant), pas par membre.

## Test en sandbox

Cartes de test Paddle (ex. `4242 4242 4242 4242`), paiements fictifs.
