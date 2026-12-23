<!-- BEGIN:nextjs-agent-rules -->

# This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

<!-- BEGIN:project-knowledge — section manuelle, ne pas écraser -->

# Connaissance du projet (pour les agents)

## Architecture
- Web : Next.js (src/), App Router, majority de client components (« use client »).
- Mobile : Flutter (mobile/), même backend. Règles spécifiques : mobile/AGENTS.md.
- Backend : Supabase (Postgres + Auth + Storage + Realtime). Schéma : supabase/*.sql.

## Deux bases de données : locale et cloud
- **Locale** : Docker (docker-compose.yml), reconstruite au 1er démarrage depuis
  supabase/*.sql dans l'ordre des montages initdb zz-01..zz-08 (base, schema,
  grants, tenants, vidange, auth_hook, community, quotas). Jetable, pour dev/tests.
- **Cloud** : projet Supabase en ligne = PRODUCTION (données réelles).
  Accès psql via CLOUD_DATABASE_URL dans .env.local (session pooler).
  Ne jamais y faire de tests destructifs ; pour les sondes, utiliser des
  transactions annulées (begin; ... rollback;).
- Les fichiers SQL du repo sont la **source de vérité** du schéma. Le cloud
  dérive dès qu'on le modifie à la main : après toute modif cloud, vérifier
  avec `./scripts/diff-schema.sh` (compare cloud vs local, lecture seule).
- Piège : `vidange.sql` n'est PAS idempotent (lignes `cron.schedule` en fin de
  fichier) et pg_cron est absent du cloud — ne pas y rejouer ces lignes.

## Règle d'or : group_id explicite partout
- Toute table métier porte un group_id (liste : TABLES_WITH_GROUP dans
  src/lib/groupStamp.ts).
- **Web** : passer par `from()` (src/lib/group.ts) — le proxy stampe group_id
  dans les payloads insert/upsert et filtre les select. Ne pas utiliser
  `supabase.from()` directement. `groupPayload()` reste disponible.
- **Mobile** : `currentGroupId()` / `withGroupId()` / `withGroupIdAll()`
  (mobile/lib/core/group_scope.dart) obligatoires sur chaque insert/upsert.
- Ne **jamais** réintroduire de valeur par défaut SQL sur group_id : elles
  ont été supprimées du cloud car elles envoyaient tout dans le groupe de
  Laurent. Rollback si besoin : voir note en fin de section.
- Forum : tables forum_* volontairement HORS TABLES_WITH_GROUP — group_id
  passé explicitement dans le code (null = sujet communauté public).

## Formats de données (ne pas « corriger » vers un autre format)
- `comments.timestamp` : TEXTE « m:ss » (ex. "1:14"), lu/écrit par
  tsToSec/secToTs (src/lib/format.ts). base.sql a été corrigé en ce sens.
- Quotas de stockage : appliqués DANS la base (trigger enforce_storage_quota,
  tables plan_quotas/bucket_limits, supabase/quotas.sql) + barrière API
  /api/upload/signed. Limites à synchroniser avec src/lib/uploadPolicy.ts.
  Le contrôle porte sur la taille DÉCLARÉE (size_bytes) ; l'app mobile ne
  déclare pas encore size_bytes (chantier ouvert, uploads mobile non comptés).

## Forum communautaire
- supabase/community.sql : lecture publique des sujets communauté, écriture
  authentifiée uniquement (auteur vérifié par RLS), votes (forum_votes).
- Pages : /forum, /forum/[id], /login (création de compte : /signup).

## Legacy cloud — ne pas supprimer sans décision du mainteneur
- Tables présentes uniquement sur le cloud : app_settings, group_members,
  playlists, playlist_items, track_deletion_requests (conservées « au cas où »,
  décision Laurent) + fonction my_group_ids() utilisée par des policies
  « auth scoped » personnalisées. Aucune n'est référencée par le code du repo.
- Colonne tracks.updated_at présente sur le cloud uniquement (avec données).

## Vérifications avant de livrer
- Web : `npm test` (node --test, tests/*.test.ts), `npm run lint`,
  `npx tsc --noEmit`, `npm run build`.
- Mobile : si le SDK Flutter n'est pas disponible sur la machine, toute modif
  Dart DOIT être validée par un `flutter analyze` + build/test sur appliance
  avant de toucher aux défauts SQL du cloud.
- Rappel rollback défauts group_id cloud (si un client ancien casse) :
  `alter table <table> alter column group_id set default '<group-id>';`

<!-- END:project-knowledge -->
