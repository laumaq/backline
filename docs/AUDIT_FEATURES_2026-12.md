# Audit & plan — prochaines fonctionnalités (chat, agenda, mix multipiste)

Date : 2026-12-14. Périmètre : portail web (Next.js, racine) + app Flutter
(`mobile/`), même backend Supabase (projet `avdkwfbigadwiqzfrhpd`).
État GitHub : à jour avec `origin/main` (0936778, PR #11). Le schéma
`supabase/schema.sql` a été réappliqué sur le bon projet (colonnes
`key_signature`/`capo`/`tags`, tables `tasks`/`rehearsals`/`events`).

## 1. Constat — ce qui existe déjà

| Domaine | État |
|---|---|
| Morceaux + versions + lecteur | ✅ web + app (waveform `peaks`, A/B) |
| Commentaires ancrés, realtime, réponses, résolus | ✅ web + app |
| Setlists (réordonnancement, key/capo, export) | ✅ web + app |
| Tâches assignées | ✅ web + app |
| Planning répètes/concerts (`rehearsals`, `events`) | ✅ web + app, export .ics (`core/ics.dart`) |
| Enregistrement micro, upload, édition par section (`/edit` splice + crossfade + RMS) | ✅ web + app |
| **Chat entre membres** | ❌ rien (hors commentaires par morceau) |
| **Agenda enrichi** (jams, dispos, sondages, rappels) | ⚠️ tables de base seules, pas de type d'événement ni de présence |
| **Mix multipiste** | ❌ seul l'edit mono-section existe (`core/audio_edit.dart`) |

## 2. Recherche — ce que font les apps existantes (déc. 2026)

### 2.1 DAW multipistes sur mobile — forces / faiblesses constatées

| App | Points positifs | Points négatifs (leçons pour nous) |
|---|---|---|
| **BandLab** | Mix Editor mobile présent avec master fader bien visible sous les pistes ; cloud auto-save ; « Takes » (comping) pour assembler une performance ; AutoMix (niveaux + pan auto) | Le vrai mix se fait au browser/desktop ; mobile = review/ajustements légers. Nouveaux outils avancés derrière paywall (Pro à ~15 $/mois). Pas d'export de stems en free |
| **GarageBand (iOS)** | 32 pistes, Smart Mixer, automation tactile, EQ/compression intégrés, gratuit | Record enable manuel par piste ; vrai multipiste simultané = interface audio externe obligatoire ; partage social maladroit |
| **Cubasis 3** | Vrai DAW sur téléphone : split/trim/stretch/quantize de régions, zoom fluide de la timeline, automation, export vers Cubase | Courbe d'apprentissage, payant ; automation sur petit écran reste pénible |
| **FL Studio Mobile** | Mixer avec pan/mute/solo/volume/routage d'effets par piste | Beaucoup moins complet que le desktop ; piano roll mobile limité |
| **n-Track Studio 9** | Pistes illimitées, 64 bits/192 kHz, plug-ins, édition non destructive | UI datée, ergonomie tactile moyenne |
| **Soundtrap Capture** | Capture multipiste mobile simple, collaboration temps réel | Mixage volontairement limité sur mobile → le finition se fait sur desktop Studio |
| **Koala** | Chopping de samples sur pads très satisfaisant, export de stems, AUv3 (interop) | Orienté beatmaking/sampling, pas un mixeur de pistes enregistrées |
| **Voloco** | Auto Mix vocal/beat en un tap, monitoring casque, segments | Mono-voix ; pas de timeline multipiste |

**Synthèse ergonomie tactile** (constats récurrents Gearspace/Reddit/revues 2026) :
- Les faders/knobs fins sont inutilisables au doigt → cibles ≥ 48 dp, faders larges, gestures accélérés (peu de déplacement = grande course).
- L'automation (courbes) est le point le plus douloureux sur petit écran → points d'ancrage simples, snap (1/4, 1 mesure), lecture qui montre le mouvement.
- Le zoom de timeline doit être fluide (pinch), avec niveaux de zoom discrets (mesure / morceau).
- Risque de drags accidentels (un doigt décale un événement) → undo/redo systématique + « audit trail » visible, mode édition verrouillable.
- Un master toujours visible (comme BandLab) rassure ; mute/solo accessibles en un geste.
- La stratégie gagnante constatée : **capture/léger edit sur mobile, mix profond sur grand écran** — nous avons les deux (web + app), il faut penser le projet comme synchronisé, pas deux mondes.

### 2.2 Chat pour groupes de musiciens
- Les groupes utilisent surtout **Discord** (salons par sujet : morceaux, concerts), **Telegram** (threads, partage de fichiers audio lourd), **WhatsApp/Signal** (simplicité, mais threads perdus).
- Apps dédiées bands (**Band Mule, Bandcase, BandHelper**) ajoutent chat + calendrier + setlists, mais écosystème fermé et payant.
- **Leçon** : un chat in-app n'a de valeur que s'il est **contextualisé** (lié à un morceau, une tâche, un événement, avec extraits audio et commentaires ancrés) — sinon il ne remplacera pas Discord.

### 2.3 Agenda de groupe
- Standard du marché : **Google Calendar partagé** + export .ics ; applis dédiées (Bandcase : sondages de dispo, présence aux répètes).
- Nous avons déjà `rehearsals`/`events` + export .ics ; il manque : type d'événement (répète/concert/jam/autre), sondage de disponibilité, présence confirmée, rappel push, setlist liée (colonne `events.setlist_id` existe déjà).

## 3. Plan proposé

### 3.1 Chat membres (moyen terme, forte valeur groupe)
- Tables : `chat_channels` (général + par morceau/tâche/événement), `chat_messages`
  (author_id, body, attachment, track_id/comment_id/tâche/événement référencé,
  parent pour réponses), realtime `postgres_changes`, `chat_reads` (badge non lus).
- Pièces jointes audio : réutiliser `/record` + `/edit` pour répondre par un **extrait audio**, upload signé bucket existant.
- V1 : canal général + canal par morceau (depuis la page track). Push FCM/APNs en V2.
- Web d'abord, miroir Flutter ensuite (convention du repo).

### 3.2 Agenda enrichi (court terme — peu coûteux, forte valeur)
- `type` sur `events`/`rehearsals` : répète / concert / jam / autre (filtrable, couleurs).
- Sondage de dispo (`availability_polls` + `poll_votes` type Doodle-lite) ; présence `attending` par membre.
- Rappels : push (V2) + email edge function (déjà listé IDEES.md).
- Lien événement → setlist (« set du soir » en un clic, `events.setlist_id` existe).
- Export .ics déjà en place ; ajouter **.ics par membre avec présences**.
- Jams = simple `type='jam'` + setlist libre + « morceaux proposés » (commentaires ancrés réutilisables).

### 3.3 Mix multipiste (le gros morceau — plan détaillé)

**Données**
- `mix_projects` (track_id source, name, member_id auteur, version) ;
  `mix_tracks` (project_id, label, color, mute, solo, volume, pan, order) ;
  `mix_clips` (track_id, file_path local + upload bucket, start_sec, offset dans le clip, fade_in/out) ;
  `mix_automation` (track_id, param volume/pan, t, value) ;
  `mix_fx` (track_id, type eq/filtre/gain, params JSON).
- Rendu : master WAV (puis encodage) uploadé comme **sous-version du morceau** (mécanisme existant) — le mix devient une version écoutable/commentable par tous.

**DSP** — on capitalise sur `core/audio_edit.dart` (WAV 16 bits, pur Dart, testé) :
1. décodage entrée (ffmpeg, existant) → PCM par piste ;
2. par clip : trim/crop (offset/durée), fades, gain ;
3. par piste : EQ biquad (3 bandes), filtre passe-haut/bas, volume, **pan (loi de pan constante)** ;
4. automation : envelopes linéaires/arrondies sur volume + pan, snap sur temps ;
5. sommation stéréo 32 bits flottant → dither 16 bits → master ;
6. comping : plusieurs « prises » par piste, sélection par swipe de région.

**Ergonomie mobile (le cœur du sujet)** — principes issus de la recherche :
1. **Un seul mode d'édition à la fois**, gros boutons : timeline (haut) / piste sélectionnée (bas, fader vertical large + pan horizontal + mute/solo) / master toujours visible.
2. Gestes : pinch = zoom timeline (niveaux discrets), long-press = menu contextuel (couper/dupliquer/supprimer), drag horizontal = déplacer un clip, bords du clip = trim, deux doigts sur fader = ajustement fin.
3. Cibles tactiles ≥ 48 dp, undo/redo global (Ctrl+Z / bouton), mode « verrouillé » contre les drags accidentels.
4. Automation = points posés au doigt sur une piste d'automation, lecture animée, snap 1/4 ou mesure.
5. Comping : les prises s'empilent, swipe gauche/droite pour choisir la région active (pattern BandLab « Takes »).
6. Toujours un **A/B** avec la version source + « écouter piste seule » (solo) en un appui.
7. Projets **locaux d'abord** (fichiers dans app dir), synchro Supabase ensuite — l'app reste utilisable hors-ligne en répète.
8. Web = édition avancée (plus d'espace), mobile = capture + ajustements + mix simple ; même modèle de projet, rendu identique des deux côtés (logique pure testée des deux côtés, comme `audio_edit.dart`).

**Phasage proposé**
- M1 (mix V1) : projet 2–8 pistes, ajout de clips depuis les versions existantes, trim/déplacement, volume + pan + mute/solo, fades, rendu master → sous-version. C'est déjà 90 % de la valeur en répète.
- M2 : EQ 3 bandes + filtre HP, automation volume/pan, comping (prises).
- M3 : effets (réverb simple par send), export stems, synchro cloud des projets, A/B auto.

### 3.4 Ordre global suggéré
1. Agenda enrichi (3.2) — rapide, utile au quotidien.
2. Chat V1 (3.1) — canal général + par morceau, extraits audio.
3. Mix V1 (3.3-M1) — puis M2/M3 selon le retour du groupe.

## 4. Notes d'implémentation
- Toute nouvelle table suit `schema.sql` (idempotent, RLS `anon` + `authenticated`).
- Logique audio pure Dart testée (`mobile/test/`), miroir web quand pertinent (`tests/`).
- Recherche de références : BandLab Mix Editor (master fader, Takes), Cubasis 3 (édition de régions tactile), Koala (pads/stems), Voloco (Auto Mix), Gearspace/Reddit 2026 (pain points tactile : faders, automation, drags accidentels).

## 5. Suivi — 2026-12-16

| Élément | État |
|---|---|
| Bug enregistrement (PCM brut sans en-tête WAV) | ✅ fix `pcm16ToWav`/`isWav` (`core/audio_edit.dart`) + ré-encapsulation dans `record_screen`, test unitaire ; 2 fichiers cassés réparés dans le bucket + `duration` corrigé en base |
| Agenda : type d'événement (répète/concert/jam/autre) | ✅ `kind` sur `rehearsals`/`events`, picker + badge web & app, appliqué en base |
| Agenda : présence (oui/peut-être/non) | ✅ tables `*_attendees`, UI web & app (compteur présents + statut perso via `memberProvider` / `loadIdentity`) |
| Chat V1 | ✅ tables `chat_messages`/`chat_reads`, écran app `/chat` + `/chat/track/:id` (realtime, lien morceau), page web `/chat` + entrée Nav |
| Mix V1 — schéma | ✅ `mix_projects`/`mix_tracks`/`mix_clips`/`mix_automation` + RLS, appliqué en base |
| Mix V1 — moteur DSP | ✅ `core/mix.dart` : `renderMix` (sommation stéréo, pan puissance constante, mute/solo, automation volume/pan, fades, trim via offset), `mixToWav`, 6 tests OK (28/28 au total) |
| Mix V1 — UI timeline multipiste | ✅ éditeur `/mix/:id` : pistes, clips depuis les versions (drag = déplacer, tap = éditer début/offset/fades), volume/pan, mute/solo, aperçu du rendu, publication en sous-version ; entrée 🎚 sur la page morceau ; cycle CRUD validé en base (création → embed → cascade delete) |
| Mix V1 — vérifs | ✅ `flutter analyze` 0 erreur, `flutter test` 28/28 (6 tests moteur mix), APK release réinstallé, démarrage OK |
| Sondages de dispo (doodle) : `availability_polls` + `poll_votes`, UI web `/planning` + app (créer/voter/supprimer, realtime, tally testé `polls.ts`/`core/polls.dart`) | ✅ code + tests (schéma à appliquer en base) |
| Notifications in-app paramétrables : `notification_prefs` (3 modes lourd/immédiat · moyen/horaire · léger/quotidien + toggle par type commentaire/tâche/agenda/sondage/chat) + `notifications`, page web `/notifications` + badge Nav 🔔 realtime, écran app `/notifications` + entrée drawer, fan-out depuis commentaire/tâche/agenda/sondage/chat (web `notify.ts` + app `core/notifications.dart`, testés) | ✅ code + tests (schéma à appliquer en base) |
| i18n 7 langues (fr/en/de/es/nl/it/pl) : web = `src/lib/i18n.tsx` + `src/lib/locales/*` (Nav + sélecteur, home, /planning, /tasks, /chat, /setlists, /notifications traduits ; type `Messages` = garantie de clés identiques) ; app = `lib/l10n/app_localizations.dart` + sélecteur de langue dans /settings (persisté), chrome/drawer/settings/notifications/planning traduits. Reste à traduire : web /tracks/[id], /setlists/[id], /record, /upload, /edit + écrans app équivalents | ✅ socle + pages principales |
| Lint/tsc web : 0 erreur (eslint ignore `mobile/**`, casts `as unknown as`, `LayoutProps` inline, `head.data`, setState-in-effect en `queueMicrotask`, `Date.now()` en state lazy) — `next build` repasse (exit 0) | ✅ |
| Partitions : table `partitions` (track_id nullable = partition sans audio, tags) + bucket privé `partitions`, web `/partitions` (upload signé, tags, filtre morceau, realtime) + section partitions sur la page morceau + Nav ; app `/partitions` (liste realtime, upload file_picker, tags, ouverture url_launcher, suppression) | ✅ code + tests (schéma+bucket à appliquer en base) |
| Métronome + accordeur : cœurs purs `tuner.ts`/`metro.ts` (web) et `core/tuner.dart`/`core/metro.dart` (app) testés (sinus synthétisés 440 Hz/82 Hz, tap tempo) ; web `/metro` (scheduler lookahead horloge AudioContext) + `/tuner` (AnalyserNode) + Nav ; app `/metro` + `/tuner` (flux micro record PCM16) + drawer. **Métronome app = piste de clics pré-renderée de 16 mesures bouclée en `LoopMode.all` (gapless, timing sample-accurate)** ; changement de tempo/mesure en cours de lecture = régénération de la piste + recale au début de la mesure courante (`_regenTrack`) | ✅ code + tests + APK release installé sur le tel (adb, arm64-v8a) |
| Rappels push (FCM/APNs), digest email (edge function), chat PJ audio | ⏳ |
| Agenda mode liste + 3 boutons (répétition/concert/événement) + récurrence (jusqu'à date / nb occurrences / indéfini 52 sem.) | ✅ web & app ; occurrences matérialisées (`series_id`), suppression occurrence ou série ; testé en base |
| Présence « tous présents par défaut » | ✅ web & app : seuls no/peut-être comptent absents, statut perso ✓/?/✗ |
| Moteur récurrence pur (Dart `core/recurrence.dart` + TS `src/lib/recurrence.ts`) | ✅ 6+5 tests (mensuel 31→28→31, until inclus, horizon 52) — app 34/34, web 45/45 |
| Mix M2 — EQ 3 bandes + passe-haut : `Biquad` (lowShelf/highShelf/peaking/highPass, coefficients RBJ canoniques Q=1/√2, stabilité vérifiée) + `TrackFx` (lowDb 100 Hz / midDb 1 kHz Q1 / highDb 8 kHz / highPassHz) appliqués par piste dans `renderMix` ; table `mix_fx` (params JSON, RLS anon+auth, **sans toucher storage.objects**) ; UI app : 3 sliders −12/+12 dB + switch passe-haut 200 Hz par piste, persistance `saveFx` ; i18n 7 langues (clés `mix.*`) ; 5 tests fréquentiels DSP (62/62 OK, analyze 0 erreur) ; APK release réinstallé sur le tel | ✅ code + tests (table `mix_fx` à appliquer en base via schema.sql) |
| Mix — miroir web : `src/lib/mix.ts` (moteur pur TS = miroir de `core/mix.dart` : Biquad RBJ, TrackFx, renderMix, mixToWav) + `tests/mix.test.ts` (13 tests, 83/83 OK) ; page `/mix/[id]` (timeline pistes/clips drag, volume/pan, mute/solo, EQ 3 bandes + passe-haut M2, aperçu WAV, download, publication en sous-version via `uploadTrack`, realtime 4 tables) ; entrée 🎚 « Projets de mix » sur la page morceau web + création de projet ; i18n `mix.*` 7 langues | ✅ code + tests + build (lint 0, tsc 0, next build OK) |
| Audit cohérence web/app + batteries de tests : rapport `docs/COHERENCE_AUDIT_2026-12.md` ; parité restaurée (estimateBpm porté en Dart `core/tempo.dart` + 10 tests tempo, `core/structure.dart` + 6 tests miroir de structure.ts) ; i18n vérifié par script (148 clés web toutes définies, getters app OK) ; schéma vs code vérifié (jonctions = schéma de base) ; web 83/83 tests/lint 0/tsc 0/build OK, app 78/78 tests/analyze 0 erreur | ✅ |
| Refonte web auth + multi-groupes : landing jolie à `/` (logo.svg + splash au chargement), login/signup restylés i18n, sélecteur `/groups` (cercles logo + nom cliquables + carte « + » → `/groups/new`, formulaire pleine page si aucun groupe + aide « compte non lié » avec uid), **toutes les pages outils déplacées sous `/[groupId]/...`** avec gate auth dans `[groupId]/layout.tsx`, liens scopés via `GLink`/`gpath`, `from()` scopé au groupe actif du segment, dashboard `/[groupId]`, API `/api/my-groups` + `/api/groups`, `group_members` + `my_group_ids()` dans tenants.sql, i18n landing/auth/groups/dash 7 langues, doc `docs/GROUPES_AUTH.md` (dont fix SQL du bug « pas de groupe » : update members set user_id) ; web 126/126 tests, lint 0, tsc 0, build OK (routes /[groupId]/* générées) | ✅ code + tests (rejouer tenants.sql en base) |
| Fix migration tenants.sql : erreur 42703 « column user_id does not exist » sur le cloud → ajout défensif `alter table members add column if not exists user_id ...` + index unique dans tenants.sql (avant my_group_id()) | ✅ (relancer tenants.sql) |
| Fix 42703 tenants.sql : la table legacy cloud `group_members` a (group_id, member_id NOT NULL, role) sans user_id → tenants.sql défensif (ajoute user_id, backfill via member_id→members.user_id, remplace la PK par (group_id, user_id), member_id nullable). Vérifié : tenants.sql + schema.sql + auth_hook.sql passent de bout en bout sur le cloud (test en transaction annulée via CLOUD_DATABASE_URL). Fix données documenté dans docs/GROUPES_AUTH.md (members.group_id → vrai groupe bf57262e « Black Sun Act ») | ✅ scripts OK (fix données à lancer côté cloud) |
