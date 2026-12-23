# Agent Supabase (supabase/)

Règles spécifiques aux fichiers SQL et au schéma. S'appliquent en plus du
AGENTS.md racine. Pour une session dédiée backend, lancer l'agent
`backend` (`.vibe/agents/backend.toml`) : `vibe --agent backend`.

## Fichiers et ordre
- Source de vérité du schéma. Ordre d'exécution : base.sql → schema.sql →
  init/zz-03-grants.sql → tenants.sql → vidange.sql → auth_hook.sql →
  community.sql → quotas.sql (montés zz-01..zz-08 dans docker-compose.yml).
- Idempotents et rejouables, SAUF vidange.sql (lignes `cron.schedule` en fin
  de fichier). pg_cron absent du cloud : ne pas y rejouer ces lignes.

## Règles de schéma
- group_id explicite partout ; JAMAIS de défaut SQL sur group_id.
- comments.timestamp : TEXTE « m:ss ».
- Quotas dans quotas.sql (trigger + plan_quotas/bucket_limits), synchronisés
  avec src/lib/uploadPolicy.ts.
- Forum : community.sql (RLS écriture authentifiée, votes forum_votes).
- Legacy cloud à préserver : app_settings, group_members, playlists,
  playlist_items, track_deletion_requests, my_group_ids(), tracks.updated_at.

## Bases
- Locale : Docker, jetable (docker exec -i backline-db psql -U supabase_admin
  -d postgres). Cloud = PRODUCTION via CLOUD_DATABASE_URL (.env.local) :
  jamais de tests destructifs, transactions annulées pour les sondes, accord
  de l'utilisateur avant toute modif. Vérifier avec ./scripts/diff-schema.sh.
