# Authentification & groupes (multi-tenant) — web

## Architecture des routes

- `/` — landing publique (présentation, CTA login/signup ou « Ouvrir mon espace » si session)
- `/login`, `/signup` — publics ; après login, redirection vers `/groups` (ou `?next=`)
- `/groups` — sélecteur de groupe (auth requis) : cartes logo-en-cercle + nom, cliquables vers `/[groupId]` ; carte « + » vers `/groups/new`. **Aucun groupe → formulaire de création en pleine page** + carte d'aide « compte non lié »
- `/groups/new` — création d'un nouveau groupe (même si on en a déjà un)
- `/[groupId]` — dashboard du groupe ; **tous les outils sont sous `/[groupId]/...`** (`/tracks`, `/setlists`, `/planning`, `/chat`, `/finances`, `/partitions`, `/metro`, `/tuner`, `/mix/[id]`, `/edit`, `/record`, `/upload`, `/notifications`, `/tasks`)
- `/forum`, `/pricing`, `/legal`, `/privacy`, `/terms` — publics
- Le layout `/[groupId]/layout.tsx` fait le **gate** : pas de session → `/login?next=…` ; session mais pas membre du groupe → `/groups`. Splash logo pendant le check.

## Scoping des données

`from()` / `groupPayload()` (`src/lib/group.ts`) utilisent le **groupe actif** du segment d'URL (`setActiveGroup` dans `groupStamp.ts`, lu par `GroupFromRoute` dans le layout racine). Les liens internes des pages outils passent par `GLink` / `gpath()` qui préfixent automatiquement `/[groupId]`.

## Modèle de données

- `groups` (tenant) + `group_id` sur toutes les tables applicatives (`tenants.sql`)
- `members.user_id` = lien principal compte Auth ↔ membre (1 groupe « principal », lu par `my_group_id()` et le hook JWT)
- `group_members` (group_id, user_id, role) = **adhésions multiples**, lu par `my_group_ids()` et l'API `/api/my-groups`
- APIs : `POST /api/onboarding` (signup), `POST /api/groups` (nouveau groupe), `GET /api/my-groups` (liste + diagnostic)

## ⚠️ À exécuter dans le SQL editor (cloud)

```sql
-- 1) rejouer tenants.sql (idempotent, vérifié OK sur le cloud en transaction
--    annulée) : ajoute group_members.user_id + backfill, my_group_ids(),
--    policies self-insert/self-read (groups, members, group_members) pour que
--    /api/my-groups et /api/groups fonctionnent avec le token user (sans
--    SUPABASE_SERVICE_ROLE_KEY), et DEFENSIF members.user_id si absent
-- 2) rejouer schema.sql (vérifié OK) : mix_fx, partitions, etc.
-- 3) rejouer auth_hook.sql (vérifié OK) : hook JWT + my_group_id() v2

-- 4) FIX DONNÉES (à exécuter une fois) : sur le cloud, les membres pointent
--    encore vers le groupe par défaut alors que les données sont dans le
--    vrai groupe « Black Sun Act » (bf57262e-d96a-4757-b89f-0c9edb91e87a) :
update members
set group_id = 'bf57262e-d96a-4757-b89f-0c9edb91e87a'
where group_id = '00000000-0000-0000-0000-000000000001';
update groups
set slug = 'black-sun-act', plan = 'pro', complimentary_pro = true
where id = 'bf57262e-d96a-4757-b89f-0c9edb91e87a';

-- 5) si un compte Auth n'est lié à aucun membre (colonne members.user_id) :
update members set user_id = '<auth uid>' where id = '<member id>';
--    uid : select id, email from auth.users;
```

## Diagnostic « authentifié mais pas de groupe »

Cause : aucune ligne `members` avec `user_id = auth.uid()` (ou `group_id` null sur ce membre). `my_group_id()` et `/api/my-groups` retournent alors vide. La page `/groups` affiche l'uid et la commande SQL ci-dessus (carte « Compte non lié »).

## Alignement app Flutter (mobile/) — 2026-12

L'app suit le même modèle multi-groupes que le web :

- `mobile/lib/core/group_scope.dart` : `myGroupIds()` lit le **RPC `my_group_ids()`**
  (même source de vérité que les policies RLS « tenant » web) ; le **groupe actif
  est persisté** (SharedPreferences `backline.active_group`) et restauré au
  démarrage s'il est toujours valide. `currentGroupId()` / `withGroupId()` /
  `withGroupIdAll()` restent obligatoires sur tout insert/upsert.
- `mobile/lib/features/auth/groups_screen.dart` (`/groups`) : picker façon web
  (cercles logo + nom, groupe actif surligné) + carte « + » ; **sans aucun groupe,
  formulaire de création pleine page** (avec indice « compte non lié » si
  `members.user_id` est vide). Création = insert `groups` + `group_members`
  (role `owner`) + `members` si absent — même logique que `POST /api/groups`.
- `AuthGate` : pas de session → login ; aucun groupe → `/groups` (création) ;
  groupe actif valide → home. Le drawer latéral a une entrée « Mes groupes ».
- Chat mobile filtré par `group_id = currentGroupId()` (même isolation que le web).

### Vérification avant release mobile

`flutter analyze` + `flutter test` + `flutter build apk`, puis test sur appareil
(AGENTS.md mobile). Les modifs Dart ne suppriment aucun défaut SQL côté cloud.

## Gestion commune de la base (cloud vs repo)

- Les fichiers `supabase/*.sql` du repo sont la **source de vérité**. Toute
  modif du schéma cloud faite à la main crée de la dérive : après chaque
  évolution d'un fichier SQL, **rejouer le fichier dans le SQL editor cloud**
  (les scripts d'init Docker ne tournent qu'au premier démarrage du volume),
  puis vérifier avec `./scripts/diff-schema.sh` (lecture seule).
- `supabase/tenants.sql` est idempotent et safe à rejouer ; ne PAS rejouer les
  lignes `cron.schedule` de `vidange.sql` sur le cloud (pg_cron absent).
- Realtime : `schema.sql` ajoute `chat_messages` à la publication
  `supabase_realtime` (déjà en place sur le cloud — vérifié).
