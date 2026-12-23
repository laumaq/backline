-- ---------------------------------------------------------------------------
-- Module finances du groupe + forum communautaire (open source).
-- Idempotent. À exécuter APRÈS tenants.sql (group_id) et schema.sql.
--
-- Finances : mouvements d'argent du groupe. Le solde par membre se calcule
-- (voir src/lib/finances.ts) : positif = le groupe doit de l'argent au membre
-- ou le membre détient de la trésorerie du groupe.
--   kind : 'expense' (dépense payée par paid_by, remboursable au groupe)
--          'income'  (recette encaissée par paid_by -> trésorerie chez lui)
--          'reimbursement' (paid_by rembourse paid_to)
-- ---------------------------------------------------------------------------
create table if not exists finances (
  id uuid primary key default gen_random_uuid(),
  group_id uuid references groups(id) on delete cascade,
  kind text not null check (kind in ('expense', 'income', 'reimbursement')),
  label text not null,
  amount numeric(12, 2) not null check (amount > 0),
  currency text not null default 'EUR',
  paid_by uuid references members(id) on delete set null,
  paid_to uuid references members(id) on delete set null,
  event_id uuid references events(id) on delete set null,
  category text,
  happened_at date not null default current_date,
  notes text,
  created_at timestamptz not null default now()
);
create index if not exists finances_group_idx on finances (group_id, happened_at desc);
alter table finances enable row level security;
drop policy if exists "finances anon all" on finances;
create policy "finances anon all" on finances for all to anon using (true) with check (true);
drop policy if exists "finances auth all" on finances;
create policy "finances auth all" on finances for all to authenticated
  using (group_id = my_group_id()) with check (group_id = my_group_id());

-- ---------------------------------------------------------------------------
-- Forum communautaire : group_id NULL = forum public de la communauté
-- (open source), lisible par tous ; group_id renseigné = forum du groupe,
-- visible uniquement par les membres authentifiés de ce groupe.
--
-- Sécurité : lecture publique pour les sujets communauté uniquement ;
-- toute écriture (sujet, réponse, vote) exige un compte authentifié et
-- enregistre son auteur. Les anciennes policies "anon all" (ouverture
-- totale) sont supprimées.
-- ---------------------------------------------------------------------------

-- membre courant de l'utilisateur authentifié (via members.user_id)
create or replace function my_member_id() returns uuid
language sql stable security definer
as $$
  select id from members where user_id = auth.uid() limit 1
$$;

create table if not exists forum_topics (
  id uuid primary key default gen_random_uuid(),
  group_id uuid references groups(id) on delete cascade, -- null = public
  title text not null,
  category text not null default 'general',
  created_by uuid references members(id) on delete set null,
  created_at timestamptz not null default now()
);
-- défensif : table déjà créée sans la colonne category
alter table forum_topics add column if not exists category text not null default 'general';
do $$
begin
  alter table forum_topics add constraint forum_topics_category_check
    check (category in ('general', 'idee', 'bug', 'entraide', 'selfhost', 'showcase'));
exception when duplicate_object then null;
end
$$;
create index if not exists forum_topics_group_idx on forum_topics (group_id, created_at desc);
alter table forum_topics enable row level security;
-- ancienne ouverture totale : supprimée
drop policy if exists "forum_topics anon all" on forum_topics;
drop policy if exists "forum_topics auth all" on forum_topics;
-- lecture : sujets communauté pour tous (anon inclus), sujets de groupe
-- pour les membres du groupe. my_group_id() vaut NULL pour anon, donc une
-- seule policy suffit.
drop policy if exists "forum_topics read" on forum_topics;
create policy "forum_topics read" on forum_topics for select to public
  using (group_id is null or group_id = my_group_id());
-- création : authentifié, auteur = soi-même, dans son groupe ou en public
drop policy if exists "forum_topics create" on forum_topics;
create policy "forum_topics create" on forum_topics for insert to authenticated
  with check (
    (group_id is null or group_id = my_group_id())
    and created_by = my_member_id()
  );
-- modification / suppression : auteur uniquement
drop policy if exists "forum_topics author update" on forum_topics;
create policy "forum_topics author update" on forum_topics for update to authenticated
  using (created_by = my_member_id()) with check (created_by = my_member_id());
drop policy if exists "forum_topics author delete" on forum_topics;
create policy "forum_topics author delete" on forum_topics for delete to authenticated
  using (created_by = my_member_id());

create table if not exists forum_posts (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references forum_topics(id) on delete cascade,
  group_id uuid references groups(id) on delete cascade, -- null = public
  author_id uuid references members(id) on delete set null,
  author_name text not null default 'Anonyme',
  body text not null,
  created_at timestamptz not null default now()
);
-- défensif : table déjà créée sans la colonne author_id
alter table forum_posts add column if not exists author_id uuid references members(id) on delete set null;
create index if not exists forum_posts_topic_idx on forum_posts (topic_id, created_at);
alter table forum_posts enable row level security;
drop policy if exists "forum_posts anon all" on forum_posts;
drop policy if exists "forum_posts auth all" on forum_posts;
-- lecture : la visibilité d'une réponse suit celle de son sujet (une
-- réponse au group_id NULL rattachée à un sujet privé ne fuit pas).
drop policy if exists "forum_posts read" on forum_posts;
create policy "forum_posts read" on forum_posts for select to public
  using (exists (
    select 1 from forum_topics t
    where t.id = topic_id and (t.group_id is null or t.group_id = my_group_id())
  ));
-- création : authentifié, auteur = soi-même, sur un sujet visible
drop policy if exists "forum_posts create" on forum_posts;
create policy "forum_posts create" on forum_posts for insert to authenticated
  with check (
    author_id = my_member_id()
    and exists (
      select 1 from forum_topics t
      where t.id = topic_id and (t.group_id is null or t.group_id = my_group_id())
    )
  );
-- modification / suppression : auteur uniquement
drop policy if exists "forum_posts author update" on forum_posts;
create policy "forum_posts author update" on forum_posts for update to authenticated
  using (author_id = my_member_id()) with check (author_id = my_member_id());
drop policy if exists "forum_posts author delete" on forum_posts;
create policy "forum_posts author delete" on forum_posts for delete to authenticated
  using (author_id = my_member_id());

-- ---------------------------------------------------------------------------
-- Votes sur les sujets (une voix par membre et par sujet) : alimentent le
-- tri "populaire" et la roadmap communautaire.
-- ---------------------------------------------------------------------------
create table if not exists forum_votes (
  topic_id uuid not null references forum_topics(id) on delete cascade,
  member_id uuid not null references members(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (topic_id, member_id)
);
alter table forum_votes enable row level security;
-- lecture : mêmes règles de visibilité que les sujets
drop policy if exists "forum_votes read" on forum_votes;
create policy "forum_votes read" on forum_votes for select to public
  using (exists (
    select 1 from forum_topics t
    where t.id = topic_id and (t.group_id is null or t.group_id = my_group_id())
  ));
-- voter / retirer son vote : authentifié, pour soi-même, sur un sujet visible
drop policy if exists "forum_votes create" on forum_votes;
create policy "forum_votes create" on forum_votes for insert to authenticated
  with check (
    member_id = my_member_id()
    and exists (
      select 1 from forum_topics t
      where t.id = topic_id and (t.group_id is null or t.group_id = my_group_id())
    )
  );
drop policy if exists "forum_votes delete" on forum_votes;
create policy "forum_votes delete" on forum_votes for delete to authenticated
  using (member_id = my_member_id());
