-- Schéma complémentaire (à exécuter dans le Supabase SQL editor).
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

-- ---------------------------------------------------------------------------
-- Partie 1 de docs/AUDIT.md : bibliothèque, setlists avancées, tâches,
-- planning (répètes & concerts). Idempotent.
-- ---------------------------------------------------------------------------

-- Métadonnées bibliothèque sur les morceaux
alter table tracks add column if not exists key_signature text; -- ex. "Mi mineur"
alter table tracks add column if not exists capo integer;         -- ex. 2
alter table tracks add column if not exists tags text[] not null default '{}';

-- Tonalité/capo propres à la setlist (peuvent différer du morceau)
alter table setlist_items add column if not exists key_signature text;
alter table setlist_items add column if not exists capo integer;

-- ---------------------------------------------------------------------------
-- Tâches du groupe (to-do assigné)
-- ---------------------------------------------------------------------------
create table if not exists tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  status text not null default 'todo'
    check (status in ('todo', 'in_progress', 'done')),
  assignee_id uuid references members(id) on delete set null,
  track_id uuid references tracks(id) on delete set null,
  due_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz
);
alter table tasks enable row level security;
drop policy if exists "tasks anon all" on tasks;
create policy "tasks anon all" on tasks for all to anon using (true) with check (true);
drop policy if exists "tasks auth all" on tasks;
create policy "tasks auth all" on tasks for all to authenticated using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Planning : répétitions & concerts
-- ---------------------------------------------------------------------------
create table if not exists rehearsals (
  id uuid primary key default gen_random_uuid(),
  title text,
  starts_at timestamptz not null,
  place text,
  notes text,
  created_at timestamptz not null default now()
);
alter table rehearsals enable row level security;
drop policy if exists "rehearsals anon all" on rehearsals;
create policy "rehearsals anon all" on rehearsals for all to anon using (true) with check (true);
drop policy if exists "rehearsals auth all" on rehearsals;
create policy "rehearsals auth all" on rehearsals for all to authenticated using (true) with check (true);

create table if not exists events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  starts_at timestamptz not null,
  place text,
  setlist_id uuid references setlists(id) on delete set null,
  notes text,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Agenda enrichi : type d'événement (répète/concert/jam/autre) + présence
-- ---------------------------------------------------------------------------
alter table rehearsals add column if not exists kind text not null default 'rehearsal'
  check (kind in ('rehearsal', 'concert', 'jam', 'other'));
alter table events add column if not exists kind text not null default 'concert'
  check (kind in ('rehearsal', 'concert', 'jam', 'other'));

create table if not exists rehearsal_attendees (
  id uuid primary key default gen_random_uuid(),
  rehearsal_id uuid not null references rehearsals(id) on delete cascade,
  member_id uuid not null references members(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'yes', 'no', 'maybe')),
  created_at timestamptz not null default now(),
  unique (rehearsal_id, member_id)
);
alter table rehearsal_attendees enable row level security;
drop policy if exists "rehearsal_attendees anon all" on rehearsal_attendees;
create policy "rehearsal_attendees anon all" on rehearsal_attendees for all to anon using (true) with check (true);
drop policy if exists "rehearsal_attendees auth all" on rehearsal_attendees;
create policy "rehearsal_attendees auth all" on rehearsal_attendees for all to authenticated using (true) with check (true);

create table if not exists event_attendees (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references events(id) on delete cascade,
  member_id uuid not null references members(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'yes', 'no', 'maybe')),
  created_at timestamptz not null default now(),
  unique (event_id, member_id)
);
alter table event_attendees enable row level security;
drop policy if exists "event_attendees anon all" on event_attendees;
create policy "event_attendees anon all" on event_attendees for all to anon using (true) with check (true);
drop policy if exists "event_attendees auth all" on event_attendees;
create policy "event_attendees auth all" on event_attendees for all to authenticated using (true) with check (true);
alter table events enable row level security;
drop policy if exists "events anon all" on events;
create policy "events anon all" on events for all to anon using (true) with check (true);
drop policy if exists "events auth all" on events;
create policy "events auth all" on events for all to authenticated using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Chat du groupe : canal 'general' + canal par morceau 'track:<id>'.
-- ---------------------------------------------------------------------------
create table if not exists chat_messages (
  id uuid primary key default gen_random_uuid(),
  channel text not null default 'general',
  author_id uuid not null references members(id) on delete cascade,
  body text,
  track_id uuid references tracks(id) on delete cascade,
  reply_to uuid references chat_messages(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists chat_messages_channel_idx on chat_messages (channel, created_at);
alter table chat_messages enable row level security;
drop policy if exists "chat_messages anon all" on chat_messages;
create policy "chat_messages anon all" on chat_messages for all to anon using (true) with check (true);
drop policy if exists "chat_messages auth all" on chat_messages;
create policy "chat_messages auth all" on chat_messages for all to authenticated using (true) with check (true);

-- Realtime : diffuser les messages du chat via postgres_changes. Idempotent.
-- Sur une base existante, rejouer ce bloc à la main (les scripts d'init ne
-- tournent qu'à la première initialisation du volume de données).
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'chat_messages'
     ) then
    alter publication supabase_realtime add table public.chat_messages;
  end if;
end $$;

-- Dernier message lu par membre et par canal (badge « non lus »)
create table if not exists chat_reads (
  member_id uuid not null references members(id) on delete cascade,
  channel text not null,
  last_read_at timestamptz not null default now(),
  primary key (member_id, channel)
);
alter table chat_reads enable row level security;
drop policy if exists "chat_reads anon all" on chat_reads;
create policy "chat_reads anon all" on chat_reads for all to anon using (true) with check (true);
drop policy if exists "chat_reads auth all" on chat_reads;
create policy "chat_reads auth all" on chat_reads for all to authenticated using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Mix multipiste : projets de mix (pistes + clips + automation + fx)
-- ---------------------------------------------------------------------------
create table if not exists mix_projects (
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references tracks(id) on delete cascade,
  name text not null,
  author_id uuid not null references members(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table mix_projects enable row level security;
drop policy if exists "mix_projects anon all" on mix_projects;
create policy "mix_projects anon all" on mix_projects for all to anon using (true) with check (true);
drop policy if exists "mix_projects auth all" on mix_projects;
create policy "mix_projects auth all" on mix_projects for all to authenticated using (true) with check (true);

create table if not exists mix_tracks (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references mix_projects(id) on delete cascade,
  label text not null,
  color text,
  "order" integer not null default 0,
  muted boolean not null default false,
  solo boolean not null default false,
  volume real not null default 1.0,
  pan real not null default 0.0
);
create index if not exists mix_tracks_project_idx on mix_tracks (project_id, "order");
alter table mix_tracks enable row level security;
drop policy if exists "mix_tracks anon all" on mix_tracks;
create policy "mix_tracks anon all" on mix_tracks for all to anon using (true) with check (true);
drop policy if exists "mix_tracks auth all" on mix_tracks;
create policy "mix_tracks auth all" on mix_tracks for all to authenticated using (true) with check (true);

create table if not exists mix_clips (
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references mix_tracks(id) on delete cascade,
  source_track_id uuid references tracks(id) on delete set null,
  file_url text,
  start_sec real not null default 0,
  offset_sec real not null default 0,
  fade_in real not null default 0,
  fade_out real not null default 0
);
create index if not exists mix_clips_track_idx on mix_clips (track_id);
alter table mix_clips enable row level security;
drop policy if exists "mix_clips anon all" on mix_clips;
create policy "mix_clips anon all" on mix_clips for all to anon using (true) with check (true);
drop policy if exists "mix_clips auth all" on mix_clips;
create policy "mix_clips auth all" on mix_clips for all to authenticated using (true) with check (true);

create table if not exists mix_automation (
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references mix_tracks(id) on delete cascade,
  param text not null check (param in ('volume', 'pan')),
  t_sec real not null,
  value real not null
);
create index if not exists mix_automation_track_idx on mix_automation (track_id, param, t_sec);
alter table mix_automation enable row level security;
drop policy if exists "mix_automation anon all" on mix_automation;
create policy "mix_automation anon all" on mix_automation for all to anon using (true) with check (true);
drop policy if exists "mix_automation auth all" on mix_automation;
create policy "mix_automation auth all" on mix_automation for all to authenticated using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Récurrence des répétitions : la tête de série porte la règle, les
-- occurrences générées référencent series_id. Horodatées individuellement
-- (présence par occurrence).
-- ---------------------------------------------------------------------------
alter table rehearsals add column if not exists series_id uuid references rehearsals(id) on delete cascade;
alter table rehearsals add column if not exists recurrence text
  check (recurrence in ('none', 'daily', 'weekly', 'monthly'));
alter table rehearsals add column if not exists recurrence_until date;
alter table rehearsals add column if not exists recurrence_count integer;
create index if not exists rehearsals_series_idx on rehearsals (series_id);

-- ---------------------------------------------------------------------------
-- Sondages de disponibilité (« doodle ») rattachés à une répétition ou un
-- événement : une question, un vote par membre (yes/no/maybe).
-- ---------------------------------------------------------------------------
create table if not exists availability_polls (
  id uuid primary key default gen_random_uuid(),
  rehearsal_id uuid references rehearsals(id) on delete cascade,
  event_id uuid references events(id) on delete cascade,
  question text not null,
  created_by uuid references members(id) on delete set null,
  closes_at timestamptz,
  created_at timestamptz not null default now(),
  check ((rehearsal_id is not null) <> (event_id is not null))
);
create index if not exists availability_polls_rehearsal_idx on availability_polls (rehearsal_id);
create index if not exists availability_polls_event_idx on availability_polls (event_id);
alter table availability_polls enable row level security;
drop policy if exists "availability_polls anon all" on availability_polls;
create policy "availability_polls anon all" on availability_polls for all to anon using (true) with check (true);
drop policy if exists "availability_polls auth all" on availability_polls;
create policy "availability_polls auth all" on availability_polls for all to authenticated using (true) with check (true);

create table if not exists poll_votes (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid not null references availability_polls(id) on delete cascade,
  member_id uuid not null references members(id) on delete cascade,
  choice text not null check (choice in ('yes', 'no', 'maybe')),
  updated_at timestamptz not null default now(),
  unique (poll_id, member_id)
);
create index if not exists poll_votes_poll_idx on poll_votes (poll_id);
alter table poll_votes enable row level security;
drop policy if exists "poll_votes anon all" on poll_votes;
create policy "poll_votes anon all" on poll_votes for all to anon using (true) with check (true);
drop policy if exists "poll_votes auth all" on poll_votes;
create policy "poll_votes auth all" on poll_votes for all to authenticated using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Notifications : préférences par membre (mode de réception + types voulus)
-- et boîte de réception in-app. Le mode ne pilote pour l'instant que
-- l'agrégation prévue (edge function de digest) ; le filtrage par type est
-- appliqué dès la création de la notification.
--   mode : 'immediate' (lourd, push/email immédiat) | 'hourly' (récap
--          horaire) | 'daily' (léger, récap quotidien)
-- ---------------------------------------------------------------------------
create table if not exists notification_prefs (
  member_id uuid primary key references members(id) on delete cascade,
  mode text not null default 'immediate'
    check (mode in ('immediate', 'hourly', 'daily')),
  on_comment boolean not null default true,
  on_task boolean not null default true,
  on_event boolean not null default true,
  on_poll boolean not null default true,
  on_chat boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table notification_prefs enable row level security;
drop policy if exists "notification_prefs anon all" on notification_prefs;
create policy "notification_prefs anon all" on notification_prefs for all to anon using (true) with check (true);
drop policy if exists "notification_prefs auth all" on notification_prefs;
create policy "notification_prefs auth all" on notification_prefs for all to authenticated using (true) with check (true);

create table if not exists notifications (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references members(id) on delete cascade,
  type text not null
    check (type in ('comment', 'task', 'event', 'poll', 'chat')),
  title text not null,
  body text,
  link text,
  actor_id uuid references members(id) on delete set null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists notifications_member_idx on notifications (member_id, created_at desc);
alter table notifications enable row level security;
drop policy if exists "notifications anon all" on notifications;
create policy "notifications anon all" on notifications for all to anon using (true) with check (true);
drop policy if exists "notifications auth all" on notifications;
create policy "notifications auth all" on notifications for all to authenticated using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Partitions (PDF/images) : rattachables à un morceau (track_id) ou seules
-- (track_id null = partition sans audio). Étiquetables (tags).
-- Fichiers dans le bucket storage "partitions".
-- ---------------------------------------------------------------------------
create table if not exists partitions (
  id uuid primary key default gen_random_uuid(),
  track_id uuid references tracks(id) on delete cascade, -- null = sans audio
  title text not null,
  file_url text not null,
  tags text[] not null default '{}',
  uploaded_by uuid references members(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists partitions_track_idx on partitions (track_id);
alter table partitions enable row level security;
drop policy if exists "partitions anon all" on partitions;
create policy "partitions anon all" on partitions for all to anon using (true) with check (true);
drop policy if exists "partitions auth all" on partitions;
create policy "partitions auth all" on partitions for all to authenticated using (true) with check (true);

-- Bucket privé pour les partitions (URLs signées côté client, comme "tracks").
-- NB : insert dans storage.buckets autorisé pour le rôle postgres.
insert into storage.buckets (id, name, public)
values ('partitions', 'partitions', false)
on conflict (id) do nothing;
-- NE PAS toucher à storage.objects ici : le rôle postgres n'en est pas
-- propriétaire (erreur 42501). Les policies du bucket se créent dans le
-- dashboard Supabase (Storage > partitions > Policies) si besoin — en
-- pratique les URLs signées (createSignedUrl / createSignedUploadUrl)
-- passent par le rôle service et n'en ont pas besoin.

-- ---------------------------------------------------------------------------
-- Mix M2 : EQ 3 bandes + passe-haut par piste de mix (params en JSON :
-- {lowDb, midDb, highDb, highPassHz}). Une ligne par mix_tracks.
-- ---------------------------------------------------------------------------
create table if not exists mix_fx (
  track_id uuid primary key references mix_tracks(id) on delete cascade,
  params jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table mix_fx enable row level security;
drop policy if exists "mix_fx anon all" on mix_fx;
create policy "mix_fx anon all" on mix_fx for all to anon using (true) with check (true);
drop policy if exists "mix_fx auth all" on mix_fx;
create policy "mix_fx auth all" on mix_fx for all to authenticated using (true) with check (true);

-- ---------------------------------------------------------------------------
-- Partitions écrites (éditeur piano-roll) : une partition = un document JSON
-- { version: 1, tempo, lanes: [ { instrument, notes: [ { p, s, d, v } ] } ] }
-- p = hauteur MIDI, s = départ en temps, d = durée en temps, v = vélocité 0..1.
-- ---------------------------------------------------------------------------
create table if not exists scores (
  id uuid primary key default gen_random_uuid(),
  track_id uuid references tracks(id) on delete cascade, -- null = sans morceau
  title text not null,
  data jsonb not null default '{"version":1,"tempo":120,"lanes":[]}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists scores_track_idx on scores (track_id);
alter table scores enable row level security;
drop policy if exists "scores anon all" on scores;
create policy "scores anon all" on scores for all to anon using (true) with check (true);
drop policy if exists "scores auth all" on scores;
create policy "scores auth all" on scores for all to authenticated using (true) with check (true);
