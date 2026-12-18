# Contribuer à Backline

Merci de ton intérêt pour Backline (AGPL-3.0). Voici comment contribuer
efficacement.

## Signaler un bug / proposer une fonctionnalité

- Utilise les [issue templates](../../issues/new/choose) du repo.
- Un bug reproductible = un bug résolu plus vite : étapes, version, captures.

## Développer

```bash
git clone <repo> && cd backline
npm install
cp .env.local.example .env.local   # URL + anon key de ton instance Supabase
npm run dev                        # http://localhost:3000
npm test                           # tests node
npm run lint
```

L'app mobile Flutter vit dans `mobile/` (`flutter run`, voir
`docs/APP_FLUTTER.md`).

## Pull requests

1. Fork → branche `feat/ma-fonctionnalite` (ou `fix/...`).
2. `npm test` et `npm run lint` doivent passer (la CI vérifie aussi `next build`).
3. Une PR = un sujet, description claire, captures si UI.
4. **Signe tes commits** (`git commit -s`) : signataire DCO, toutes les
   contributions sont publiées sous AGPL-3.0.

## Style

- TypeScript strict côté web, Dart `flutter analyze` propre côté mobile.
- Pas de secrets dans le code ni les commits (`.env*` est ignoré).
- Commentaires en français ou anglais, décrivant le comportement du code.

## Licence

En soumettant une PR, tu acceptes que ta contribution soit publiée sous
[AGPL-3.0](LICENSE), comme tout le projet.
