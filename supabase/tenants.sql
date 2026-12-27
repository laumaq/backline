-- ---------------------------------------------------------------------------
-- Multi-tenant (cloud Backline) : un groupe = un tenant.
-- Idempotent : safe à rejouer. À exécuter APRÈS base.sql et schema.sql.
--
-- Tant que le portail historique tourne en anon, les policies
-- "anon all" restent actives ; les policies "authenticated" ci-dessous
-- assurent l'isolation par tenant pour l'app cloud (Auth).
-- ---------------------------------------------------------------------------

create table if not exists groups (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text unique,
  plan text not null default 'free' check (plan in ('free', 'pro')),
  paddle_customer_id text,
  paddle_subscription_id text,
  storage_bytes bigint not null default 0,
  last_activity_at timestamptz not null default now(),
  deleted_at timestamptz, -- vidange des groupes inactifs (cloud gratuit)
  created_at timestamptz not null default now()
);
-- défensif : si la table groups existait déjà (créée à la main sans certaines
-- colonnes), on les ajoute avant l'insert ci-dessous.
alter table groups add column if not exists name text;
alter table groups add column if not exists slug text;
alter table groups add column if not exists plan text;
-- pro offert (fondateur, testeurs) : plan='pro' sans abonnement Paddle.
-- Non concerné par la vidange (qui ne purge que les groupes free).
alter table groups add column if not exists complimentary_pro boolean not null default false;
alter table groups add column if not exists paddle_customer_id text;
alter table groups add column if not exists paddle_subscription_id text;
alter table groups add column if not exists storage_bytes bigint;
alter table groups add column if not exists last_activity_at timestamptz;
alter table groups add column if not exists deleted_at timestamptz;
alter table groups add column if not exists created_at timestamptz;
create unique index if not exists groups_slug_idx on groups (slug);
alter table groups alter column plan set default 'free';
alter table groups alter column storage_bytes set default 0;
alter table groups alter column last_activity_at set default now();
alter table groups alter column created_at set default now();
do $$
begin
  alter table groups add constraint groups_plan_check check (plan in ('free', 'pro'));
exception when duplicate_object then null;
end
$$;

alter table groups enable row level security;
drop policy if exists "groups anon all" on groups;
create policy "groups anon all" on groups for all to anon using (true) with check (true);

-- groupe par défaut (tenant historique)
insert into groups (id, name, slug, plan)
values ('00000000-0000-0000-0000-000000000001', 'Default', 'default', 'pro')
on conflict (id) do nothing;

-- group_id sur toutes les tables applicatives
do $$
declare t text;
begin
  foreach t in array array['members','comment_types','tracks','comments',
    'comment_types_junction','comment_recipients_junction','setlists','setlist_items',
    'tasks','rehearsals','events','rehearsal_attendees','event_attendees',
    'chat_messages','chat_reads','mix_projects','mix_tracks','mix_clips','mix_automation',
    'mix_fx','availability_polls','poll_votes','notification_prefs','notifications','partitions','scores']
  loop
    execute format('alter table %I add column if not exists group_id uuid references groups(id) on delete cascade', t);
  end loop;
end
$$;

-- backfill : tout le contenu existant appartient au groupe par défaut
update members set group_id = '00000000-0000-0000-0000-000000000001' where group_id is null;
do $$
declare t text;
begin
  foreach t in array array['comment_types','tracks','comments',
    'comment_types_junction','comment_recipients_junction','setlists','setlist_items',
    'tasks','rehearsals','events','rehearsal_attendees','event_attendees',
    'chat_messages','chat_reads','mix_projects','mix_tracks','mix_clips','mix_automation',
    'mix_fx','availability_polls','poll_votes','notification_prefs','notifications','partitions','scores']
  loop
    execute format('update %I set group_id = ''00000000-0000-0000-0000-000000000001'' where group_id is null', t);
  end loop;
end
$$;

-- lien compte Auth <-> membre (défensif : schema.sql peut ne pas avoir été
-- rejoué sur le cloud — sans cette colonne, my_group_id() plante 42703)
alter table members add column if not exists user_id uuid references auth.users(id) on delete cascade;
create unique index if not exists members_user_id_idx on members (user_id);

-- tenant courant de l'utilisateur authentifié (via members.user_id)
create or replace function my_group_id() returns uuid
language sql stable security definer
as $$
  select group_id from members where user_id = auth.uid() limit 1
$$;

-- policies d'isolation par tenant pour le rôle authenticated
do $$
declare t text;
begin
  foreach t in array array['members','comment_types','tracks','comments',
    'comment_types_junction','comment_recipients_junction','setlists','setlist_items',
    'tasks','rehearsals','events','rehearsal_attendees','event_attendees',
    'chat_messages','chat_reads','mix_projects','mix_tracks','mix_clips','mix_automation',
    'mix_fx','availability_polls','poll_votes','notification_prefs','notifications','partitions','scores','groups']
  loop
    execute format('drop policy if exists "%s tenant read" on %I', t, t);
    -- isolation stricte : un utilisateur authentifié ne voit que SON groupe
    -- (le portail web historique reste servi par les policies "anon all")
    if t = 'groups' then
      execute format('create policy "groups tenant read" on groups for select to authenticated using (id = my_group_id())');
    else
      execute format('create policy "%s tenant read" on %I for select to authenticated using (group_id = my_group_id())', t, t);
    end if;
    if t <> 'groups' then
      execute format('drop policy if exists "%s tenant write" on %I', t, t);
      execute format('create policy "%s tenant write" on %I for all to authenticated using (group_id = my_group_id()) with check (group_id = my_group_id())', t, t);
    else
      execute format('drop policy if exists "groups tenant write" on groups');
      execute format('create policy "groups tenant write" on groups for all to authenticated using (id = my_group_id()) with check (id = my_group_id())');
    end if;
  end loop;
end
$$;

-- activité du groupe (alimente last_activity_at pour la clause de vidange)
create or replace function touch_group() returns trigger
language plpgsql security definer
as $$
begin
  if new.group_id is not null then
    update groups set last_activity_at = now() where id = new.group_id;
  end if;
  return new;
end
$$;
do $$
declare t text;
begin
  foreach t in array array['tracks','comments','setlists','tasks','chat_messages','partitions','rehearsals','events','scores']
  loop
    execute format('drop trigger if exists touch_group_%s on %I', t, t);
    execute format('create trigger touch_group_%s after insert or update on %I for each row execute function touch_group()', t, t);
  end loop;
end
$$;

-- index tenant
create index if not exists members_group_idx on members (group_id);
do $$
declare t text;
begin
  foreach t in array array['tracks','comments','setlists','setlist_items','tasks','chat_messages','notifications','partitions','rehearsals','events','scores']
  loop
    execute format('create index if not exists %I_group_idx on %I (group_id)', t, t);
  end loop;
end
$$;

-- ---------------------------------------------------------------------------
-- Adhésions multi-groupes : un utilisateur Auth peut appartenir à plusieurs
-- groupes. members.user_id reste le lien « principal » (my_group_id()),
-- group_members liste toutes les adhésions (utilisé par le sélecteur de
-- groupe web /groups via /api/my-groups).
-- ---------------------------------------------------------------------------
create table if not exists group_members (
  group_id uuid not null references groups(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'admin', 'member')),
  created_at timestamptz not null default now()
);
-- défensif : la table legacy du cloud a (group_id, member_id NOT NULL, role)
-- sans user_id ni created_at -> on ajoute les colonnes manquantes et on
-- backfill user_id depuis member_id -> members.user_id.
alter table group_members add column if not exists user_id uuid references auth.users(id) on delete cascade;
alter table group_members add column if not exists created_at timestamptz not null default now();
update group_members gm set user_id = m.user_id
from public.members m
where gm.member_id = m.id and gm.user_id is null;
-- PK sur (group_id, user_id) : on remplace l'ancienne PK legacy (group_id,
-- member_id) si présente, puis on rend member_id nullable (colonne legacy).
do $$
begin
  alter table group_members drop constraint if exists group_members_pkey;
  alter table group_members add primary key (group_id, user_id);
exception when duplicate_table then null;
end
$$;
alter table group_members alter column member_id drop not null;
alter table group_members enable row level security;
drop policy if exists "group_members anon all" on group_members;
create policy "group_members anon all" on group_members for all to anon using (true) with check (true);
drop policy if exists "group_members self read" on group_members;
create policy "group_members self read" on group_members for select to authenticated
  using (user_id = auth.uid());
drop policy if exists "group_members self write" on group_members;
create policy "group_members self write" on group_members for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ensemble des groupes de l'utilisateur authentifié
create or replace function my_group_ids() returns setof uuid
language sql stable security definer
as $$
  select group_id from public.group_members where user_id = auth.uid()
  union
  select group_id from public.members where user_id = auth.uid() and group_id is not null
$$;

-- ---------------------------------------------------------------------------
-- Policies permettant à un utilisateur Auth de créer/rejoindre un groupe
-- avec son propre token (sans service role) : /groups, /api/groups,
-- /api/my-groups côté web.
-- ---------------------------------------------------------------------------
drop policy if exists "groups self insert" on groups;
create policy "groups self insert" on groups for insert to authenticated with check (true);

drop policy if exists "members self insert" on members;
create policy "members self insert" on members for insert to authenticated with check (user_id = auth.uid());

-- lecture de son propre membre même sans groupe encore rattaché
drop policy if exists "members self read" on members;
create policy "members self read" on members for select to authenticated using (user_id = auth.uid());

-- lecture des groupes dont on est membre (multi-groupes)
drop policy if exists "groups member read" on groups;
create policy "groups member read" on groups for select to authenticated
  using (id in (select group_id from public.group_members where user_id = auth.uid()));
