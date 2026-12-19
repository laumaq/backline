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
