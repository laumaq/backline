-- Init self-host : schéma auth minimal + rôles attendus par le schéma applicatif.
-- GoTrue (auth) complétera ensuite le schéma auth et ses tables au premier boot.
create schema if not exists auth;
create table if not exists auth.users (
  id uuid primary key default gen_random_uuid()
);

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin;
  end if;
end
$$;

grant usage on schema public to anon, authenticated, service_role;
grant all on all tables in schema public to anon, authenticated, service_role;
grant all on all sequences in schema public to anon, authenticated, service_role;

-- pg_cron : tâches planifiées (ex. vidange des groupes inactifs, digest
-- des notifications). Nécessite shared_preload_libraries=pg_cron (voir
-- docker-compose.yml, service db).
create extension if not exists pg_cron;
