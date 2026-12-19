#!/bin/bash
# Init exécuté APRÈS l'init interne de l'image supabase/postgres (ordre
# alphabétique : "init-scripts/..." < "zz-...") : crée les rôles applicatifs
# avec le même mot de passe que postgres, et pose les stubs auth/storage.
set -e

psql -v ON_ERROR_STOP=1 -v POSTGRES_PASSWORD="$POSTGRES_PASSWORD" --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<'EOSQL'
-- psql n'interpole pas :'VAR' dans les blocs $$...$$ : on passe par \gexec.
select format('create role %I noinherit login password %L',
              r.rolname, :'POSTGRES_PASSWORD')
from (values ('authenticator'), ('supabase_admin'), ('supabase_auth_admin'), ('supabase_storage_admin')) as r(rolname)
where not exists (select from pg_roles where pg_roles.rolname = r.rolname)
\gexec

-- L'init interne de l'image crée ces rôles SANS mot de passe : on force le
-- mot de passe (idempotent) pour que l'auth scram fonctionne depuis le réseau.
select format('alter role %I login password %L', r.rolname, :'POSTGRES_PASSWORD')
from (values ('authenticator'), ('supabase_admin'), ('supabase_auth_admin'), ('supabase_storage_admin')) as r(rolname)
\gexec

-- Stub du schéma auth (le schéma auth complet est créé par les migrations
-- GoTrue au premier boot).
create schema if not exists auth;
create table if not exists auth.users (
  id uuid primary key default gen_random_uuid()
);

-- Stub du schéma storage (complété par storage-api au premier boot).
create schema if not exists storage;
create table if not exists storage.buckets (
  id text primary key,
  name text,
  public boolean
);

create extension if not exists pg_cron;
EOSQL
