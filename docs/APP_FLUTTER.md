# Plan app Flutter « Backline » — portail du groupe (v2, avec Auth)

Même repo, dossier `mobile/`. Le Next.js reste à la racine (Vercel inchangé).
Backend 100 % partagé : même projet Supabase (REST + Storage signé + Realtime).

## Différences clés avec le web

- **Auth Supabase** (email + mot de passe, PKCE) : `members.user_id` relie
  `auth.users` au membre. L'app n'a plus de sélecteur « Je suis… » anonyme.
- **Peaks pré-calculés** (`tracks.peaks`, JSON, pyramide multi-résolution) :
  indispensable pour une waveform zoomable façon Audacity sur mobile sans
  décoder tout le fichier. Calcul à l'upload côté web (`decodeAudioData`).
- **Lecteur global** `just_audio` : lecture continue entre écrans, seek précis,
  cache offline (`CachingAudioSource`), plus tard contrôles écran verrouillé
  via `audio_service`.

## Stack

`supabase_flutter`, `just_audio`, `flutter_riverpod`, `go_router`, `intl`
(+ plus tard : `audio_waveforms` ou rendu custom des peaks, `file_picker`,
`share_plus`, `audio_service`).

## Écrans (web → app)

| Web | Flutter |
|---|---|
| `/` | `TracksListScreen` (groupement par titre, statut, lecteur inline) |
| `/tracks/[id]` | `TrackDetailScreen` (waveform, commentaires ancrés, realtime, filtres, version A/B avec position conservée) |
| `/upload` | `UploadScreen` |
| `/record` | `RecordScreen` (micro, WAV PCM, wakelock ; upload signé direct) |
| `/edit` | `EditScreen` (remplacer M.x–M.y par un extrait d'une autre version, crossfade + RMS, sous-version) |
| `/setlists`, `/setlists/[id]` | `SetlistsScreen`, `SetlistDetailScreen` ✅ |

## Phases

0. ✅ Fait : squelette compilable (`mobile/`), Auth (login/gate/membre lié), `schema.sql` v2 (`members.user_id` + policies commentés).
1. ✅ Fait : `TracksListScreen` + lecteur global + URLs signées.
2. ✅ Fait (v1) : TrackDetailScreen — waveform (peaks calculés en local via ffmpeg, pyramide Dart pur), seek par tap, sélecteur de version avec position conservée, commentaires ancrés + realtime + ajout. ✅ Commentaires : édition/suppression (auteur), réponses, résolu, filtre non résolus, type. Reste : zoom multi-résolution.
3. ✅ Enregistrement micro (`RecordScreen`, `record` + wakelock) et édition de sections (`EditScreen` : splice en Dart pur `core/audio_edit.dart` + décodage ffmpeg, upload signé comme sous-version). ✅ Upload fichier existant fait (`UploadScreen`, `file_picker` + durée via métadonnées, upload signé). Reste : tempo manuel + détection à l'upload.
4. ✅ Fait (v1) : SetlistsScreen + SetlistDetailScreen (`ReorderableListView`, ajout/retrait, notes, durée totale, lien vers le morceau). ✅ Tonalité/capo éditables + export .txt (`share_plus`).
5. ✅ Fait : `audio_service` (contrôles média écran verrouillé, lecture écran éteint) + `flutter_foreground_task` (enregistrement micro 100 % écran éteint). Reste : cache offline, notifications push (FCM/APNs — rendu possible par Auth).

## Notes

- URLs signées : re-signées à chaque lecture (TTL 1 h), repli `getPublicUrl`
  si le bucket est encore public.
- Distribution interne : APK Android en sideload, iOS via TestFlight.
- Tests : `flutter test` (miroir des tests node du web sur `core/format.dart` + `core/audio_edit.dart`).
- PWA web (côté racine) : `public/manifest.webmanifest` + `public/sw.js` (cache shell + fichiers audio signés), installable hors-ligne.
