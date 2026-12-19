-- ---------------------------------------------------------------------------
-- Hook Auth : injecte group_id dans le JWT (app_metadata) à chaque émission
-- de token, pour que my_group_id() / les policies RLS lisent le claim sans
-- jointure. Idempotent. À exécuter APRÈS tenants.sql, en tant que postgres
-- (owner avec BYPASSRLS, sinon la lecture de members est filtrée par RLS).
--
-- Activation :
--  - Supabase cloud : Auth → Hooks → Custom access token → cette fonction
--  - self-host : GOTRUE_HOOK_CUSTOM_ACCESS_TOKEN_* (voir docker-compose.yml)
-- ---------------------------------------------------------------------------

create or replace function public.custom_access_token_hook(event jsonb)
returns jsonb
language plpgsql
stable
as $$
declare
  claims jsonb;
  gid uuid;
  uid uuid;
begin
  uid := (event ->> 'user_id')::uuid;
  select group_id into gid from public.members where user_id = uid limit 1;
  claims := coalesce(event -> 'claims', '{}'::jsonb);
  -- rôle explicite (PostgREST en a besoin pour SET ROLE)
  if coalesce(claims ->> 'role', '') = '' then
    claims := jsonb_set(claims, '{role}', '"authenticated"');
  end if;
  if gid is not null then
    -- Tentative de claim custom à la racine du JWT. NOTE : sur le GoTrue
    -- self-host, les custom claims racine sont ignorés à l'émission du token
    -- (vérifié : le claim group_id disparaît, app_metadata est réécrit avec
    -- provider/providers). my_group_id() retombe alors sur la table members,
    -- ce qui fonctionne. On pose quand même le claim : sur Supabase cloud
    -- (hook natif) il est conservé et évite une requête par appel.
    claims := jsonb_set(claims, '{group_id}', to_jsonb(gid));
  end if;
  return jsonb_set(event, '{claims}', claims);
end;
$$;

-- GoTrue appelle le hook via pg-functions avec le rôle supabase_auth_admin
grant usage on schema public to supabase_auth_admin;
grant execute on function public.custom_access_token_hook(jsonb) to supabase_auth_admin;
grant select on public.members to supabase_auth_admin;

-- my_group_id v2 : claim JWT (racine) d'abord, fallback table members
create or replace function public.my_group_id() returns uuid
language sql stable security definer
as $$
  select coalesce(
    nullif(auth.jwt() ->> 'group_id', '')::uuid,
    (select group_id from public.members where user_id = auth.uid() limit 1)
  )
$$;
