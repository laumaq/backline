# Checklist de lancement — Backline Cloud (SaaS)

État au 2026-12-19. Un seul prérequis infra bloque encore la mise en production payante : un **nom
de domaine** (webhook public + TLS). Le numéro de TVA belge est demandé (en
régime de franchise < 25 k€ : numéro attribué, pas de déclarations périodiques,
Paddle gère la TVA des clients en tant que merchant of record). Tout le reste
est prêt et testé en local.

## Bloquant — à faire quand la TVA est dispo

| # | Action | Où | Statut |
|---|---|---|---|
| 1 | Numéro de TVA belge (attribué même en franchise < 25 k€, sans déclarations périodiques) | admin — déjà demandé | ✅ |
| 2 | Vérification d'entreprise Paddle live (KYB : identité + n° entreprise BCE / n° TVA) | dashboard Paddle → Get paid | ⏳ prêt, à lancer |
| 3 | Réserver un nom de domaine + DNS vers le serveur | registrar | ⏳ en attente |
| 4 | TLS en terminaison (Caddy/nginx) devant Kong 8000/8443 | serveur | ⏳ bloqué par #3 |
| 5 | Webhook Paddle live : `https://<domaine>/api/paddle/webhook` + secret `PADDLE_WEBHOOK_SECRET` | dashboard Paddle → Notifications | ⏳ bloqué par #3 |
| 6 | Passer `PADDLE_ENV=live` + `PADDLE_API_KEY_LIVE` (clé live, jamais en clair) | secrets serveur | ⏳ prêt, à activer |
| 7 | Premier paiement réel de test (carte réelle, petit montant, remboursable) | Paddle live | ⏳ après #2 |

## Prêt et testé (sandbox / local)

| # | Élément | Preuve | Statut |
|---|---|---|---|
| 1 | Catalogue Paddle sandbox (8 €/mois, 80 €/an) | IDs dans `docs/PAIEMENT.md` | ✅ |
| 2 | Catalogue Paddle live créé (mêmes prix) | `pro_01ma7c023h15ztw93r6ewwgkjf` + 2 prix | ✅ (inactif tant que compte non vérifié) |
| 3 | Checkout hébergé Paddle via `/api/paddle/checkout` | testé en sandbox | ✅ |
| 4 | Webhook signé → `groups.plan` (created→pro, canceled→free) | testé en local, 401 si non signé | ✅ |
| 5 | Pro offert (`complimentary_pro`) protégé du webhook et de la vidange | testé en local | ✅ |
| 6 | Onboarding multi-groupe (signup → groupe + membre) | testé en local (docker) | ✅ |
| 7 | Isolation RLS par tenant (lecture/écriture cross-tenant → 403) | testé en local | ✅ |
| 8 | Scoping `group_id` automatique sur tout le front web | testé en local (2 groupes) | ✅ |
| 9 | Vidange groupes free inactifs (12 mois, rappels m9/m10/m11/j7/j1) | testé en local | ✅ |
| 10 | Self-host Docker complet | `docs/SELF-HOST.md`, 9 conteneurs validés | ✅ |
| 11 | Landing `/landing` + tarifs `/pricing` dynamiques | 200 en local | ✅ |
| 12 | CI GitHub Actions (lint + tests + build) | `.github/workflows/ci.yml` | ✅ |
| 13 | Tests : 102 unitaires web, 78 Flutter | `npm test`, `flutter test` | ✅ |
| 14 | Repo public, AGPL-3.0, historique audité sans secrets | `git log` | ✅ |

## Juste après le lancement

- Activer la vidange en prod : job cron sur `/api/cron/purge` (secret
  `CRON_SECRET`) ou pg_cron interne (déjà en place en self-host).
- Surveiller les premiers webhooks live (dashboard Paddle → Notifications →
  delivery status).
- Ouvrir un canal de support (email) et le lier dans la landing.

## Rappels sécurité

- Ne jamais coller de clé API (Paddle/Supabase) dans un chat, un ticket ou
  un commit. Si c'est arrivé : révoquer immédiatement et regénérer.
- Les clés secrètes vivent uniquement dans `.env.local` (git-ignoré) et les
  secrets du serveur de production.
