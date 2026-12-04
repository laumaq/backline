# Audit — fonctionnalités utiles pour la gestion du travail d'un groupe de musique

Date : 2026-12-03. Périmètre : portail web (Next.js, racine du repo) + app Flutter
(`mobile/`), même backend Supabase. Cet audit part de l'existant et propose des
fonctionnalités classées par pertinence pour le travail de groupe.

## 1. Ce qui existe déjà (constat)

### Données (supabase/schema.sql + schéma de base)
- `tracks` : titre, date, fichier (bucket privé `tracks`, URLs signées), statut
  (`draft` / `in_progress` / `validated` / `set_ready`), `version_label`,
  `duration`, métriques (`tempo_bpm`, `offset_sec`, `beats_per_bar`), `structure`
  (sections en mesures), `peaks` (pyramide pour la waveform mobile).
- `comments` : ancrés en temps (`timestamp`), auteur, type, destinataires,
  réponses (parent), `resolved`, realtime (postgres_changes).
- `members`, `comment_types`, `setlists`, `setlist_items` (position, notes).
- App Flutter : `members.user_id` relie `auth.users` au membre.

### Web (`src/app`)
- Home groupée par titre, dernière version en avant, lecteur inline.
- Page morceau : waveform (wavesurfer) zoomable, timeline en mesures, commentaires
  clic-droit/ancrés, filtres, édition/suppression, sélecteur de version A/B avec
  position conservée, édition de la structure (sections colorées).
- `/upload` (avec import structure/tempo de la dernière version), `/record`
  (micro + wake lock), `/edit` (splice de sections, crossfade + RMS, sous-version).
- Setlists : création, réordonnancement par drag, notes par morceau, ajout de
  versions.

### App Flutter (`mobile/lib`)
- Auth email/mot de passe (PKCE), liste des morceaux + lecteur global just_audio,
  `/record` et `/edit` (portés du web, logique Dart pure testée).

### Idées déjà parkées
- `docs/IDEES.md` (notifications email/push, recherche home, deep-links, A/B
  synchronisé, admin UI, suppression de version…) et `docs/APP_FLUTTER.md`
  (détail morceau avec waveform peaks, upload fichier, setlists, polish).

## 2. Axes prioritaires proposés

### A. Répétitions & concerts (planning du groupe) — forte valeur, peu coûteux
Le groupe répète et joue ; aujourd'hui il n'y a aucun calendrier partagé.
- Tables `rehearsals` (date/heure, lieu, présents, morceaux prévus, notes) et
  `events` (concert : date, lieu, setlist_id, lien billetterie).
- Vue calendrier (mois/semaine) web + mobile ; export `.ics` pour les agendas
  perso.
- App : rappels de répète/concert (push FCM/APNs — rendu possible par Auth).
- Setlist liée à un événement ; « set du soir » en un clic depuis l'événement.

### B. Setlists avancées (préparation des concerts)
- Duplication de setlist, durée totale, tonalité/capo par morceau dans la setlist
  (colonnes sur `setlist_items` ou sur le morceau), lecture enchaînée,
  partage (lien public en lecture seule) et **export PDF/impression** (fiche de
  set pour la scène).
- Historiser les setlists jouées (lier un `event` à la setlist réellement jouée).

### C. Bibliothèque de morceaux (répertoire)
- Métadonnées : tonalité, capo, tempo (déjà), **auteur/compositeur**, tags,
  notes/description, difficulté, paroles (colonne texte ou table `lyrics` avec
  ancres de sections), liens de référence (YouTube/Spotify/autre) — tous
  recherchables.
- Recherche plein texte + tri + filtres (statut, tag, tonalité) sur la home
  (déjà listé dans IDEES.md) ; archivage des morceaux abandonnés.
- Paroles synchronisées avec la lecture (time-coded) — extension naturelle des
  commentaires ancrés.

### D. Workflow de validation (qui a validé quoi)
- Le statut existe mais sans trace : table `track_validations`
  (track_id, member_id, at) — « Validé par » affiché sur la home et la page
  morceau ; relance automatique (notification) vers ceux qui n'ont pas validé.
- Historique d'écoute (`listens` : track_id, member_id, at, position) pour
  alimenter « à réécouter » et les stats.

### E. Tâches du groupe (to-do partagé)
- Table `tasks` : titre, description, assigné (member), échéance, statut
  (à faire / en cours / fait), lié à un morceau (track_id optionnel).
  Exemples concrets : « mixer la v3 du morceau X », « imprimer les setlists ».
- Vue liste/kanban simple web + mobile ; notification au destinataire.

### F. Commentaires & communication
- Recherche plein texte + export (.txt) des commentaires d'un morceau.
- Notifications email (edge function + pg_net + Resend) et push mobile aux
  destinataires ; badge « nouveaux commentaires » (table `comment_reads`).
  (Déjà dans IDEES.md.)
- Pièces jointes : répondre par un **extrait audio** (réutilise /record +
  /edit), joindre une image (partition photo).
- Deep-link `?t=83` + bouton « copier le lien » sur chaque commentaire.

### G. Administration & modération (sans SQL)
- Admin UI : membres (lier user_id), rôles (admin/membre), types de commentaires,
  tags ; suppression/renommage de version (avec ses commentaires), modération
  des commentaires (déjà listé dans IDEES.md).
- RLS : activer les policies `authenticated` commentées dans schema.sql pour
  l'app ; passer le bucket en fully privé côté app aussi.

### H. Fichiers généraux (au-delà de l'audio)
- Bucket `files` (ou dossier dans `tracks`) : partitions PDF, photos de set,
  contrats, rider — attachés à un morceau, une setlist ou un événement.
- Limite de taille/quotas, nettoyage des versions obsolètes (garde-fous admin).

### I. Statistiques & rétrospective
- Morceaux les plus écoutés/travaillés, répartition des statuts, commentaires
  ouverts par membre, temps passé en répète — petit dashboard admin.

### J. Mobile / offline / ergonomie
- PWA web (service worker, cache) pour usage hors-ligne ; contrôles média écran
  verrouillé (`audio_service`) ; **vrai enregistrement écran éteint** (service
  foreground Android + `FOREGROUND_SERVICE_MICROPHONE`).
- Détail morceau mobile : waveform depuis `tracks.peaks` (zoom multi-résolution),
  commentaires ancrés + realtime, switch de version A/B (déjà planifié).
- Upload de fichier existant depuis le téléphone (file_picker) + setlists mobile.

## 3. Priorisation suggérée

1. **Court terme, fort impact** : A (répètes/concerts + .ics), B (setlist : durée
   totale, duplication, export PDF), E (tâches assignées), C-partiel (tonalité,
   capo, tags + recherche/filtres home).
2. **Moyen terme** : D (validations tracées), F (notifications + recherche
   commentaires + extraits audio en réponse), I (dashboard).
3. **Plus lourd / infra** : H (fichiers généraux), J (PWA offline, foreground
   service), G (admin UI complète + RLS renforcé).

## 4. Notes d'implémentation

- Toute nouvelle table suit le modèle de `schema.sql` : idempotent
  (`create table if not exists`, `add column if not exists`), RLS avec policies
  `anon` (web) + `authenticated` (app) à activer ensemble.
- Web d'abord (Vercel) puis miroir Flutter dans `mobile/lib/features/`, comme
  pour /record et /edit ; logique métier pure testée des deux côtés
  (`tests/*.test.ts` côté web, `mobile/test/*.dart` côté app).
- Les peaks (`tracks.peaks`) calculés à l'upload web restent la source de la
  waveform mobile — à généraliser aux nouveaux uploads (record/edit) si besoin.
