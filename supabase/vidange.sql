-- ---------------------------------------------------------------------------
-- Vidange des groupes inactifs (cloud gratuit).
-- Idempotent. À exécuter APRÈS tenants.sql. Nécessite pg_cron + pg_net
-- (préinstallés dans supabase/postgres ; pg_cron est préchargé via
-- shared_preload_libraries dans docker-compose.yml).
--
-- Règle : groupe FREE sans activité depuis 12 mois → purge.
-- Notifications in-app (table notifications) vers tous les membres :
--   - mensuelles à 9, 10, 11 mois  (kind m9/m10/m11)
--   - J-7 et J-1                      (kind d7/d1)
-- À 12 mois : le groupe est marqué deleted_at (lecture seule), les lignes sont
-- supprimées (cascade group_id), et les fichiers storage sont purgés par la
-- route /api/cron/purge (appelée via pg_net). 30 jours après deleted_at,
-- le groupe est définitivement supprimé.
-- Les groupes PRO ne sont jamais touchés tant que l'abonnement est actif.
-- ---------------------------------------------------------------------------

create table if not exists group_notices (
  group_id uuid not null references groups(id) on delete cascade,
  kind text not null check (kind in ('m9', 'm10', 'm11', 'd7', 'd1')),
  sent_at timestamptz not null default now(),
  primary key (group_id, kind)
);
alter table group_notices enable row level security;
drop policy if exists "group_notices anon all" on group_notices;
create policy "group_notices anon all" on group_notices for all to anon using (true) with check (true);

-- seuils (jours) associés aux kinds
create or replace function notice_kind_for(days_inactive int) returns text
language sql immutable as $$
  select case
    when days_inactive >= 365 then null          -- purge, pas de notif
    when days_inactive >= 358 then 'd1'
    when days_inactive >= 358 - 7 then 'd7'    -- approx : on envoie d7 à J-7
    when days_inactive >= 334 then 'm11'
    when days_inactive >= 304 then 'm10'
    when days_inactive >= 273 then 'm9'
    else null
  end
$$;

-- envoie les notifications d'inactivité dues (appelée chaque jour par pg_cron)
create or replace function notify_inactive_groups() returns void
language plpgsql security definer as $$
declare
  g record;
  m record;
  k text;
  days int;
begin
  for g in
    select id, name, last_activity_at
    from groups
    where deleted_at is null
      and plan = 'free'
      and last_activity_at < now() - interval '273 days' -- >= 9 mois
  loop
    days := floor(extract(epoch from (now() - g.last_activity_at)) / 86400);
    foreach k in array array['m9', 'm10', 'm11', 'd7', 'd1']
    loop
      -- seuil de ce kind atteint et pas encore envoyé
      if (k = 'm9'  and days >= 273) or
         (k = 'm10' and days >= 304) or
         (k = 'm11' and days >= 334) or
         (k = 'd7'  and days >= 358) or
         (k = 'd1'  and days >= 364) then
        insert into group_notices (group_id, kind) values (g.id, k)
        on conflict (group_id, kind) do nothing;
        if found then
          for m in select id from members where group_id = g.id loop
            insert into notifications (member_id, type, title, body, link)
            values (
              m.id,
              'event',
              'Votre groupe Backline va être supprimé',
              format('Aucune activité depuis %s jours sur « %s ». Sans activité, le groupe sera supprimé (stockage vidangé). Connectez-vous pour le conserver.', days, g.name),
              '/'
            );
          end loop;
        end if;
      end if;
    end loop;
  end loop;
end
$$;

-- purge les groupes inactifs depuis >= 365 jours (free uniquement) :
-- marque deleted_at, supprime le contenu (cascade), notifie une dernière fois.
create or replace function purge_inactive_groups() returns void
language plpgsql security definer as $$
declare
  g record;
  m record;
begin
  for g in
    select id, name from groups
    where deleted_at is null
      and plan = 'free'
      and last_activity_at < now() - interval '365 days'
  loop
    update groups set deleted_at = now() where id = g.id;
    for m in select id from members where group_id = g.id loop
      insert into notifications (member_id, type, title, body, link)
      values (m.id, 'event', 'Groupe supprimé pour inactivité',
              format('« %s » n''a eu aucune activité depuis 12 mois : le stockage a été vidangé.', g.name), '/');
    end loop;
    -- suppression différée du groupe (cascade) dans 30 jours via la route cron
    perform pg_notify('backline_purge', g.id::text);
  end loop;
end
$$;

-- suppression définitive des groupes deleted_at depuis plus de 30 jours
create or replace function hard_delete_old_groups() returns void
language plpgsql security definer as $$
begin
  delete from groups
  where deleted_at is not null
    and deleted_at < now() - interval '30 days';
end
$$;

-- jobs pg_cron (quotidien à 3h UTC)
select cron.schedule('backline-notify-inactive', '0 3 * * *', 'select notify_inactive_groups()');
select cron.schedule('backline-purge-inactive', '0 4 * * *', 'select purge_inactive_groups()');
select cron.schedule('backline-hard-delete', '0 5 * * *', 'select hard_delete_old_groups()');
