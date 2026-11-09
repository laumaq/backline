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
├── app.dart                   thème + go_router
├── core/
│   ├── supabase.dart          client (--dart-define)
│   ├── format.dart            fmt / fmtDuration / frDate / tsToSec
│   └── player_service.dart    just_audio global (lecture continue entre écrans)
└── features/
    ├── auth/                  login (email+mdp), AuthGate, memberProvider
    └── tracks/                liste groupée par titre + lecteur inline
```

## Phases suivantes (voir ../docs/APP_FLUTTER.md)

2. Détail morceau : waveform (peaks pré-calculés), commentaires ancrés + realtime.
3. Upload (file_picker, durée, tempo).
4. Setlists (ReorderableListView, export).
5. Polish : cache offline, contrôles média écran verrouillé (audio_service).
