#!/bin/bash
# diff-schema.sh — compare la structure de deux bases Backline (tables,
# colonnes, policies, triggers, fonctions) et affiche les écarts.
#
# Usage :
#   ./scripts/diff-schema.sh                    # cloud (.env.local) vs local (docker)
#   CLOUD_DATABASE_URL=... LOCAL_DATABASE_URL=... ./scripts/diff-schema.sh
#
# CLOUD_DATABASE_URL : chaîne de connexion Postgres du cloud (voir .env.local,
#   « Session pooler » du dashboard Supabase). Défaut : lu dans .env.local.
# LOCAL_DATABASE_URL : si défini, connexion psql directe ; sinon le conteneur
#   docker « backline-db » est utilisé (user supabase_admin, db postgres).
#
# Le script ne fait QUE de la lecture (information_schema, pg_catalog).
set -euo pipefail
cd "$(dirname "$0")/.."

# charge CLOUD_DATABASE_URL depuis .env.local si absent de l'environnement
if [ -z "${CLOUD_DATABASE_URL:-}" ] && [ -f .env.local ]; then
  CLOUD_DATABASE_URL=$(grep -E '^CLOUD_DATABASE_URL=' .env.local | head -1 | cut -d= -f2-)
fi
if [ -z "${CLOUD_DATABASE_URL:-}" ]; then
  echo "CLOUD_DATABASE_URL manquant (dans l'env ou dans .env.local)" >&2
  exit 1
fi

DUMP="select 'TABLE '||table_name from information_schema.tables where table_schema='public' and table_type='BASE TABLE'
union all select 'COL '||table_name||'.'||column_name||' | '||data_type||' | null:'||is_nullable||' | def:'||coalesce(column_default,'-') from information_schema.columns where table_schema='public'
union all select 'POL '||tablename||' | '||policyname||' | '||cmd||' | '||array_to_string(roles,',') from pg_policies where schemaname='public'
union all select 'TRG '||tgrelid::regclass::text||' | '||tgname from pg_trigger where not tgisinternal
union all select 'FN '||p.proname||'('||pg_get_function_identity_arguments(p.oid)||')' from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
order by 1;"

dump_cloud() {
  docker exec -i -e CLOUD_DATABASE_URL backline-db psql "$CLOUD_DATABASE_URL" -tA -c "$DUMP"
}
dump_local() {
  if [ -n "${LOCAL_DATABASE_URL:-}" ]; then
    docker exec -i -e LOCAL_DATABASE_URL backline-db psql "$LOCAL_DATABASE_URL" -tA -c "$DUMP"
  else
    docker exec -i backline-db psql -U supabase_admin -d postgres -tA -c "$DUMP"
  fi
}

CLOUD=$(mktemp); LOCAL=$(mktemp)
trap 'rm -f "$CLOUD" "$LOCAL"' EXIT
dump_cloud > "$CLOUD"
dump_local > "$LOCAL"

echo "=== Écarts structure cloud (</> = présent seulement d'un côté) ==="
echo "    < = cloud seulement   > = local seulement"
diff "$CLOUD" "$LOCAL" || true
echo
echo "Astuce : les tables internes Supabase (tenants, extensions, schema_migrations,"
echo "schémas cron/realtime) et les tables legacy du cloud (app_settings, group_members,"
echo "playlists, track_deletion_requests) peuvent apparaître : ce n'est pas forcément"
echo "un problème, voir docs/SELF-HOST.md et GOVERNANCE.md."
