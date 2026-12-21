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
-- (open source), lisible par tous ; group_id renseigné = forum du groupe.
-- ---------------------------------------------------------------------------
create table if not exists forum_topics (
  id uuid primary key default gen_random_uuid(),
  group_id uuid references groups(id) on delete cascade, -- null = public
  title text not null,
  created_by uuid references members(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists forum_topics_group_idx on forum_topics (group_id, created_at desc);
alter table forum_topics enable row level security;
drop policy if exists "forum_topics anon all" on forum_topics;
create policy "forum_topics anon all" on forum_topics for all to anon using (true) with check (true);
drop policy if exists "forum_topics auth all" on forum_topics;
create policy "forum_topics auth all" on forum_topics for all to authenticated
  using (group_id is null or group_id = my_group_id())
  with check (group_id is null or group_id = my_group_id());

create table if not exists forum_posts (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references forum_topics(id) on delete cascade,
  group_id uuid references groups(id) on delete cascade, -- null = public
  author_name text not null default 'Anonyme',
  body text not null,
  created_at timestamptz not null default now()
);
create index if not exists forum_posts_topic_idx on forum_posts (topic_id, created_at);
alter table forum_posts enable row level security;
drop policy if exists "forum_posts anon all" on forum_posts;
create policy "forum_posts anon all" on forum_posts for all to anon using (true) with check (true);
drop policy if exists "forum_posts auth all" on forum_posts;
create policy "forum_posts auth all" on forum_posts for all to authenticated
  using (group_id is null or group_id = my_group_id())
  with check (group_id is null or group_id = my_group_id());
