-- ---------------------------------------------------------------------------
-- Quotas de stockage : taille des fichiers + consommation par groupe.
-- Idempotent. À exécuter APRÈS base.sql, schema.sql et tenants.sql.
-- ---------------------------------------------------------------------------

alter table tracks add column if not exists size_bytes bigint;
alter table partitions add column if not exists size_bytes bigint;

-- recalcule groups.storage_bytes à partir des fichiers déclarés
create or replace function public.recalc_group_storage(gid uuid)
returns void
language plpgsql
security definer
as $$
declare
  total bigint;
begin
  select coalesce(sum(coalesce(size_bytes, 0)), 0) into total
  from tracks where group_id = gid;
  select total + coalesce(sum(coalesce(size_bytes, 0)), 0) into total
  from partitions where group_id = gid;
  update groups set storage_bytes = total where id = gid;
end
$$;

create or replace function public.track_storage_trigger() returns trigger
language plpgsql
security definer
as $$
begin
  if tg_op = 'DELETE' then
    perform public.recalc_group_storage(old.group_id);
  else
    perform public.recalc_group_storage(new.group_id);
  end if;
  return null;
end
$$;

drop trigger if exists tracks_storage on tracks;
create trigger tracks_storage after insert or update of size_bytes or delete on tracks
  for each row execute function public.track_storage_trigger();

drop trigger if exists partitions_storage on partitions;
create trigger partitions_storage after insert or update of size_bytes or delete on partitions
  for each row execute function public.track_storage_trigger();

-- backfill de la conso actuelle
update groups g set storage_bytes = (
  select coalesce(sum(coalesce(t.size_bytes,0)),0) from tracks t where t.group_id = g.id
) + (
  select coalesce(sum(coalesce(p.size_bytes,0)),0) from partitions p where p.group_id = g.id
);

-- ---------------------------------------------------------------------------
-- Application des quotas DANS la base : un trigger BEFORE refuse toute
-- écriture (insert/update de size_bytes) qui dépasse le max par fichier ou
-- le quota du plan du groupe — même en contournant l'API /api/upload/signed
-- (insert REST direct). Les limites vivent dans des tables : source de
-- vérité unique, modifiable par SQL sans redéployer l'app.
-- Synchroniser avec src/lib/uploadPolicy.ts (QUOTA_BYTES / MAX_FILE_BYTES).
--
-- Limite honnête : le contrôle porte sur la taille DÉCLARÉE (size_bytes).
-- Les octets réellement stockés ne sont pas visibles depuis Postgres sans
-- toucher à storage.objects (géré par storage-api) ; un client malveillant
-- peut donc mentir sur la taille. La barrière serveur + les buckets privés
-- restent la protection principale du cloud ; ce trigger est la deuxième
-- ligne de défense, y compris pour les auto-hébergés qui modifient le client.
-- Les lignes sans size_bytes (ex. app mobile actuelle) ne sont pas bloquées.
-- ---------------------------------------------------------------------------

create table if not exists plan_quotas (
  plan text primary key,
  max_storage_bytes bigint not null
);
insert into plan_quotas (plan, max_storage_bytes) values
  ('free', 1073741824),  -- 1 Go
  ('pro', 21474836480)   -- 20 Go
on conflict (plan) do update set max_storage_bytes = excluded.max_storage_bytes;

create table if not exists bucket_limits (
  bucket text primary key,
  max_file_bytes bigint not null
);
insert into bucket_limits (bucket, max_file_bytes) values
  ('tracks', 209715200),    -- 200 Mo par morceau
  ('partitions', 31457280)  -- 30 Mo par partition
on conflict (bucket) do update set max_file_bytes = excluded.max_file_bytes;

create or replace function public.enforce_storage_quota() returns trigger
language plpgsql
security definer
as $$
declare
  v_gid uuid;
  v_plan text;
  v_used bigint;
  v_quota bigint;
  v_maxfile bigint;
  v_newsize bigint;
begin
  v_newsize := coalesce(new.size_bytes, 0);
  if v_newsize <= 0 then
    return new; -- pas de taille déclarée : rien à contrôler
  end if;
  v_gid := new.group_id;
  if v_gid is null then
    return new; -- hors tenant
  end if;

  select max_file_bytes into v_maxfile from public.bucket_limits
    where bucket = tg_table_name;
  if v_maxfile is not null and v_newsize > v_maxfile then
    raise exception 'fichier trop volumineux (max % Mo)', round(v_maxfile / 1048576.0);
  end if;

  select g.plan, g.storage_bytes into v_plan, v_used
    from public.groups g where g.id = v_gid;
  if not found then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    -- storage_bytes inclut déjà l'ancienne taille de la ligne modifiée
    v_used := v_used - coalesce(old.size_bytes, 0);
  end if;

  select max_storage_bytes into v_quota from public.plan_quotas
    where plan = coalesce(v_plan, 'free');
  v_quota := coalesce(v_quota, 1073741824);

  if v_used + v_newsize > v_quota then
    raise exception 'quota de stockage dépassé pour le plan %', coalesce(v_plan, 'free');
  end if;
  return new;
end
$$;

drop trigger if exists tracks_quota on tracks;
create trigger tracks_quota before insert or update of size_bytes on tracks
  for each row execute function public.enforce_storage_quota();

drop trigger if exists partitions_quota on partitions;
create trigger partitions_quota before insert or update of size_bytes on partitions
  for each row execute function public.enforce_storage_quota();
