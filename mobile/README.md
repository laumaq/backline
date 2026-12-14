# App mobile — Black Sun Act (Flutter)

Mêmes données que le portail web (même projet Supabase), avec **Supabase Auth**
(email + mot de passe). Le site Next.js reste à la racine du repo et n'est pas
impacté.

## Premier lancement (à faire sur ta machine, le SDK Flutter n'est pas dans le repo)

```bash
cd mobile
flutter create .        # génère android/ et ios/ (ne touche pas à lib/)
flutter pub get
flutter test            # tests unitaires (test/format_test.dart)
flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co \
            --dart-define=SUPABASE_ANON_KEY=yyy
```

## Auth côté Supabase

1. Activer **Email** dans Authentication > Providers (désactiver la confirmation
   email si usage interne sans boîte mail fiable).
2. Exécuter `../supabase/schema.sql` (colonne `members.user_id`).
3. Associer chaque compte à un membre :
   `update members set user_id = '<auth user id>' where id = '<member id>';`
   (l'app affiche le user_id si le compte n'est pas lié).

## Structure

```
lib/
├── main.dart                  init Supabase + ProviderScope
├── app.dart                   thème + go_router (/ , /record, /edit)
├── core/
│   ├── supabase.dart          client (--dart-define)
│   ├── format.dart            fmt / fmtDuration / frDate / tsToSec / slugify
│   ├── tempo.dart             mesures <-> secondes (port du web)
│   ├── audio_edit.dart        splice + crossfade + égalisation RMS + WAV (pur Dart, testé)
│   ├── peaks.dart            pyramide de peaks pour la waveform (pur Dart, testé)
│   ├── track_upload.dart      upload signé bucket "tracks" + insert (miroir du web)
│   └── player_service.dart    just_audio global (lecture continue entre écrans)
└── features/
    ├── auth/                  login (email+mdp), AuthGate, memberProvider
    ├── tracks/                liste + TrackDetailScreen (waveform, versions, commentaires)
    └── tracks/                liste + TrackDetailScreen (waveform, versions, commentaires)
    ├── record/                RecordScreen : micro (record, WAV PCM) + wakelock
    ├── upload/                UploadScreen : fichier audio existant (file_picker)
    └── edit/                  EditScreen : remplacer une section (M.x–M.y), crossfade + RMS, WAV
```

## Enregistrement & édition (miroir du web /record et /edit)

- **Enregistrement** : `record` en PCM 16 bits (WAV) + **service foreground**
  `flutter_foreground_task` (notification « Enregistrement en cours ») :
  l'enregistrement continue **même écran éteint**. *Wakelock* en complément.
  Sur Android 14+, si le build râle, ajouter dans `android/app/src/main/AndroidManifest.xml`
  (généré par `flutter create .`) :
  `<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE" />`.
- **Lecture** : `audio_service` — contrôles média sur l'écran verrouillé et
  lecture qui continue écran éteint (service foreground mediaPlayback).
- **Édition** : décodage des deux fichiers via `ffmpeg_kit_flutter_new` en WAV
  44,1 kHz, splice en Dart pur (`core/audio_edit.dart`, mêmes algorithmes et tests
  que le web), résultat uploadé comme sous-version de la source
  (libellé `edit <source> (M.x–M.y)`).
- Note RLS : si l'insert `tracks` échoue côté app (rôle `authenticated`), activer
  les policies commentées dans `../supabase/schema.sql`.

## Phases suivantes (voir ../docs/APP_FLUTTER.md)

2. Détail morceau : waveform (peaks pré-calculés), commentaires ancrés + realtime.
3. Upload fichier existant (file_picker, durée, tempo).
4. Setlists (ReorderableListView, export).
5. Polish : cache offline. ✅ Fait : contrôles média écran verrouillé
   (audio_service) + vrai enregistrement écran éteint (flutter_foreground_task).
