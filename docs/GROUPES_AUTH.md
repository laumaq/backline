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
