-- Schéma de BASE de Backline (tables historiques du portail), à exécuter
-- AVANT schema.sql (schéma complémentaire). Idempotent : safe à rejouer.

create table if not exists members (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists comment_types (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists tracks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  recording_date date,
  file_url text not null,
  created_at timestamptz not null default now()
);

create table if not exists comments (
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references tracks(id) on delete cascade,
  author_id uuid not null references members(id) on delete cascade,
  content text,
  parent_comment_id uuid references comments(id) on delete set null,
  -- Temps d'ancrage audio au format texte « m:ss » (ex. "1:14"), tel que le
  -- code web/mobile le lit et l'écrit (tsToSec / secToTs, src/lib/format.ts ;
  -- types.ts : timestamp: string | null). Ne pas remettre en real : les
  -- insertions en texte échoueraient.
  timestamp text,
  created_at timestamptz not null default now()
);

create table if not exists comment_types_junction (
  comment_id uuid not null references comments(id) on delete cascade,
  type_id uuid not null references comment_types(id) on delete cascade,
  primary key (comment_id, type_id)
);

create table if not exists comment_recipients_junction (
  comment_id uuid not null references comments(id) on delete cascade,
  member_id uuid not null references members(id) on delete cascade,
  primary key (comment_id, member_id)
);

-- RLS : lecture/écriture pour la clé anon (cohérent avec schema.sql).
do $$
declare t text;
begin
  foreach t in array array['members', 'comment_types', 'tracks', 'comments',
                          'comment_types_junction', 'comment_recipients_junction']
  loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists "%s anon all" on %I', t, t);
    execute format('create policy "%s anon all" on %I for all to anon using (true) with check (true)', t, t);
  end loop;
end
$$;
