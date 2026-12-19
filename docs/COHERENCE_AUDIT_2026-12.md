# Audit de cohérence web / app — 2026-12-18

Gros tour de vérification : parité des fonctionnalités, schéma Supabase, i18n,
batteries de tests des deux côtés. Commandes exécutées et résultats en bas.

## 1. Matrice de parité fonctionnalités

| Fonctionnalité | Web | App | Cœur pur testé |
|---|---|---|---|
| Bibliothèque morceaux (versions, statuts, tags, tonalité/capo) | ✅ /tracks/[id] | ✅ | format/tempo ✅✅ |
| Édition splice (remplacer une section) | ✅ /edit | ✅ /edit | audioEdit/audio_edit ✅✅ |
| Structure (sections + couleurs) | ✅ structure.ts | ✅ core/structure.dart (ajouté ce tour) | ✅✅ structure_test |
| Setlists (+ tonalité/capo par item) | ✅ /setlists | ✅ /setlists | — |
| Tâches | ✅ /tasks | ✅ /tasks | — |
| Agenda (types, présence, récurrence) | ✅ /planning | ✅ /planning | recurrence ✅✅ |
| Doodle (sondages dispo) | ✅ | ✅ | polls ✅✅ |
| Chat (général + par morceau) | ✅ /chat | ✅ /chat, /chat/track/:id | — |
| Notifications (prefs 3 modes + inbox) | ✅ /notifications | ✅ /notifications | notifications ✅✅ |
| Partitions (upload signé, tags) | ✅ /partitions | ✅ /partitions | — |
| Métronome | ✅ /metro | ✅ /metro (piste clics bouclée) | metro ✅✅ |
| Accordeur | ✅ /tuner | ✅ /tuner | tuner ✅✅ |
| Détection tempo auto | ✅ estimateBpm | ✅ estimateBpm (porté ce tour) | ✅ tempo_test |
| Mix multipiste V1 + M2 (EQ 3 bandes + passe-haut) | ✅ /mix/[id] | ✅ /mix/:projectId | mix ✅✅ (miroir TS/Dart) |
| Enregistrement | ✅ /record | ✅ /record | audio_edit ✅✅ |
| Upload | ✅ /upload | ✅ /upload | trackUpload ✅ / — |
| Extras app-only | — | now-playing, planning/past, settings, cache local, peaks (waveform) | peaks ✅ |
| Extras web-only | page d'accueil liste/recherche | (couvert par l'app) | — |

Routes : parité 1:1 sur les fonctionnalités communes (15 routes web, 17 app dont 3 app-only infra).

## 2. Schéma Supabase vs code

- Toutes les tables utilisées (`.from(...)`) des deux côtés existent dans
  `supabase/schema.sql`, sauf `comment_types_junction` /
  `comment_recipients_junction` qui appartiennent au **schéma de base**
  (hors schema.sql complémentaire) — présentes en base, pas un bug.
- Buckets : `tracks` + `partitions` utilisés des deux côtés, tous deux dans
  le schéma. `mix_fx` ajouté (à appliquer en base via le SQL editor).
- RLS : chaque table du schéma complémentaire a ses policies anon + auth.

## 3. i18n (7 langues : fr/en/de/es/nl/it/pl)

- Web : 148 clés `t(...)` utilisées, **toutes définies** dans fr.ts (vérifié
  par script) ; le type `Messages` force les 7 locales à jour (tsc 0).
- App : getters `AppLocalizations` utilisés tous définis ; clés dynamiques
  (kinds.*, notif.modes.*, notif.types.*) présentes dans les 7 dicts.
- Nouveaux ajouts ce tour : `mix.*` web (30 clés × 7 locales) + app
  (5 clés × 7 locales).
- **Reste connu** : web non traduit : /tracks/[id], /setlists/[id], /record,
  /upload, /edit (texte en dur) ; app : plusieurs écrans en dur (tracks,
  setlists, tasks, chat, record, upload, mix V1 partiellement).

## 4. Batteries de tests

| Suite | Web (node:test) | App (flutter test) |
|---|---|---|
| audioEdit / mix / metro / tuner / tempo / structure | ✅ 83 tests au total | ✅ 78 tests au total |
| polls / recurrence / notifications | ✅ | ✅ |
| format / ics | ✅ | ✅ |
| peaks | — (app-only) | ✅ |
| rename dialog (widget) | — | ✅ |

Ajoutés ce tour : `mobile/test/tempo_test.dart` (10 tests, dont `estimateBpm`
porté en Dart — parité web/app restaurée), `mobile/lib/core/structure.dart`
+ `mobile/test/structure_test.dart` (6 tests, miroir de structure.ts),
`tests/mix.test.ts` (13 tests, moteur mix miroir).

Non testable raisonnablement (couplé Supabase/SharedPreferences) : notify.ts
(logique pure déléguée à notifications.ts testé), trackUpload/partitionUpload
(slugify testé via format), settings, local_cache.

## 5. Écarts trouvés et corrigés ce tour

1. `estimateBpm` existait uniquement côté web → porté en Dart
   (`core/tempo.dart`) + tests miroirs.
2. Pas de cœur `structure` testé côté app → `core/structure.dart` créé
   (palette cyclique sans doublon adjacent, miroir exact de structure.ts).
3. 2 erreurs eslint préexistantes sur `/metro` (accès ref pendant le render)
   → corrigées via `useEffect` ; lint web repasse à 0 erreur.

## 6. Commandes & résultats (2026-12-18)

- Web : `npm test` **83/83**, `npm run lint` **0 erreur**, `npx tsc --noEmit` **0**, `npm run build` **OK** (route /mix/[id] générée).
- App : `flutter test` **78/78**, `flutter analyze` **0 erreur** (97 infos/warnings préexistants).

## 7. Restes connus (non bloquants)

- Traduction des pages restantes (liste §3).
- Push FCM/APNs + digest email : bloqués sans credentials (pas de
  google-services.json / clé APNs dans le repo).
- Chat PJ audio, mix M3 (réverb, stems, comping).
- `schema.sql` ne décrit pas le schéma de base (tracks/members/comments/
  jonctions) — documenté ici pour mémoire.
