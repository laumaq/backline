-- Schéma complémentaire pour le portail interne (à exécuter dans Supabase SQL editor).
-- Idempotent : safe à rejouer.

-- ---------------------------------------------------------------------------
-- Statuts des morceaux + libellé de version
-- ---------------------------------------------------------------------------
alter table tracks add column if not exists status text
  check (status in ('draft', 'in_progress', 'validated', 'set_ready'));
alter table tracks add column if not exists version_label text;
alter table tracks add column if not exists duration real;

-- Métriques musicales : tempo (BPM), offset de départ (s), mesures (ex. 4/4)
alter table tracks add column if not exists tempo_bpm real;
alter table tracks add column if not exists offset_sec real not null default 0;
alter table tracks add column if not exists beats_per_bar integer not null default 4;
-- Sections ordonnées : {label, startBar, endBar, color} avec bornes inclusives.
alter table tracks add column if not exists structure jsonb not null default '[]'::jsonb;

-- Pyramide de peaks (JSON) pré-calculée à l'upload : pour la waveform de l'app
-- Flutter (zoom multi-résolution sans décoder tout le fichier sur mobile).
alter table tracks add column if not exists peaks jsonb;

-- ---------------------------------------------------------------------------
-- Commentaires : résolution + auteur (déjà présent mais defensif)
-- ---------------------------------------------------------------------------
alter table comments add column if not exists resolved boolean not null default false;
alter table comments add column if not exists updated_at timestamptz;

-- ---------------------------------------------------------------------------
-- Setlists
-- ---------------------------------------------------------------------------
create table if not exists setlists (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists setlist_items (
  id uuid primary key default gen_random_uuid(),
  setlist_id uuid not null references setlists(id) on delete cascade,
  track_id uuid not null references tracks(id) on delete cascade,
  position integer not null,
  notes text
);

create index if not exists setlist_items_setlist_idx on setlist_items (setlist_id, position);

-- ---------------------------------------------------------------------------
-- RLS : lecture/écriture pour la clé anon (usage interne).
-- Le portail web conserve ce fonctionnement ; l'app Flutter utilise Auth.
-- ---------------------------------------------------------------------------
alter table setlists enable row level security;
alter table setlist_items enable row level security;

drop policy if exists "setlists anon all" on setlists;
create policy "setlists anon all" on setlists for all to anon using (true) with check (true);

drop policy if exists "setlist_items anon all" on setlist_items;
create policy "setlist_items anon all" on setlist_items for all to anon using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Lien compte Auth (app Flutter) <-> membre
-- ---------------------------------------------------------------------------
alter table members add column if not exists user_id uuid references auth.users(id) on delete cascade;
create unique index if not exists members_user_id_idx on members (user_id);
-- Après création d'un compte Auth, l'admin le lie au membre correspondant :
-- update members set user_id = '<auth uid>' where id = '<member id>';

-- ---------------------------------------------------------------------------
-- RLS renforcé pour les utilisateurs authentifiés (exemples, à activer quand
-- l'app est prête — le portail web reste en anonyme lisible) :
--
-- create policy "comments insert own (auth)" on comments for insert to authenticated
--   with check (author_id in (select id from members where user_id = auth.uid()));
-- create policy "comments update own (auth)" on comments for update to authenticated
--   using (author_id in (select id from members where user_id = auth.uid()));
-- create policy "tracks insert (auth)" on tracks for insert to authenticated with check (true);
-- create policy "setlists all (auth)" on setlists for all to authenticated using (true) with check (true);
-- create policy "setlist_items all (auth)" on setlist_items for all to authenticated using (true) with check (true);
-- create policy "storage read signed (auth)" on storage.objects for select to authenticated
--   using (bucket_id = 'tracks');
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- Bucket privé : retirer l'accès public, le portail passe en URLs signées.
-- update storage.buckets set public = false where id = 'tracks';
-- (commenté : à exécuter manuellement quand tu es prêt)
-- ---------------------------------------------------------------------------
