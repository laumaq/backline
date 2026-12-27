# Guide utilisateur — Backline

Backline centralise la logistique d'un groupe de musique : morceaux,
commentaires, setlists, planning, chat, tâches et mix.

## Compte et groupe

- **Créer un compte** : `/signup` (email + mot de passe). Un groupe est créé
  automatiquement à la première connexion (`/api/onboarding`).
- Le portail web historique fonctionne aussi en mode invité (identité locale
  dans le navigateur) pour un groupe unique.

## Morceaux (`/`)

- Upload audio (WAV/MP3) avec **waveform**, lecture avec **offset**, tempo
  (BPM) et mesures.
- Métadonnées : statut (brouillon → validé), version, tonalité, capo, tags.
- **Commentaires horodatés** sur la timeline, avec types et destinataires,
  réponse en fil, marque « résolu ».
- **Partitions** (PDF/images) rattachées au morceau.
- **Chat par morceau** (canal `track:<id>`) + canal général.
- **Mix multipiste** : projet de mix avec pistes, clips, automation
  volume/pan, EQ 3 bandes + passe-haut.

## Setlists (`/setlists`)

- Créer/renommer/supprimer des setlists, réordonner les morceaux (positions).
- Tonalité et capo **par morceau de la setlist** (peuvent différer du morceau).
- Export PDF de la setlist.

## Planning (`/planning`)

- Répétitions et concerts (lieu, notes), **récurrence** (hebdo, mensuelle…),
  **présences** par membre (yes/no/maybe/pending).
- **Sondages de disponibilité** (doodle) rattachés à une répète ou un concert.
- Export `.ics` des événements.

## Tâches (`/tasks`)

To-do assignables à un membre, liés ou non à un morceau, avec échéance et statut.

## Chat (`/chat`)

Canal général + un canal par morceau. Réponses en fil, badges de non-lus.

## Enregistrer (`/record`), Métronome (`/metro`), Accordeur (`/tuner`)

- Record : capture micro (WAV) directement dans le navigateur.
- Métronome : BPM, mesures, subdivisions.
- Accordeur : détection de hauteur pour guitare/basse.

## Notifications (`/notifications`)

Boîte de réception in-app (commentaires, tâches, événements, sondages, chat)
avec préférences par type et mode de réception (immédiat / horaire / quotidien).

## Offres (`/pricing`)

- **Gratuit** : 1 groupe, 5 membres, 20 morceaux, 1 Go.
- **Pro** (8 €/mois ou 80 €/an, via Paddle) : membres illimités, 20 Go,
  exports PDF, rappels push, support prioritaire.

## App mobile

L'app Flutter (`mobile/`) reprend ces fonctionnalités avec en plus le lecteur
audio hors-ligne. Voir `docs/APP_FLUTTER.md`.

## Self-host

Guide complet dans `docs/SELF-HOST.md` (Docker, une commande).

## Partitions écrites (éditeur piano-roll) — web & mobile

En plus des partitions fichier (PDF/images), tu peux **écrire et écouter une
partition** : page `/[groupId]/partitions` (web) → section « Partitions
écrites », ou écran `/partitions` (mobile) → même section, bouton « ＋ Nouvelle
partition » → éditeur `/[groupId]/score` (web) / `/score` (mobile).

- **Notation classique directement éditable** : portées, clé de sol/fa,
  armure (−7♭ à +7♯), chiffrage (4/4, 3/4, 2/4, 6/8, 3/8), altérations
  ♯/♭/♮, têtes pleines/creuses, hampes, crochets, lignes supplémentaires,
  barres de mesure. Clic sur la portée = poser/retirer une note à cette hauteur
  et cette position ; le curseur avance de la durée choisie (ronde → double
  croche).
- Pistes multi-instruments avec banques de sons : **piano, guitare clean,
  guitare drive, guitare disto, basse, batterie** (36=kick, 38=snare, 42=hat,
  46=open hat).
- Lecture par synthèse PCM hors-ligne (mêmes algorithmes web `src/lib/score.ts`
  et mobile `core/score_synth.dart`) : rendu identique des deux côtés.
- Sauvegarde dans la table `scores` (JSON), scopée au groupe actif.

⚠️ Cloud : rejouer `supabase/schema.sql` (crée la table `scores`) puis
`supabase/tenants.sql` (ajoute `scores` aux policies tenant + group_id),
puis vérifier avec `./scripts/diff-schema.sh`.
