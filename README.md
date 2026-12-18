# Backline

**Backline** est un outil de gestion de groupe de musique : bibliothèque de
morceaux avec versions et commentaires ancrés dans l'audio, setlists,
planning (répétitions, concerts, présences), tâches, chat par morceau,
sondages de disponibilité, partitions et mix multipiste.

- **Web** : Next.js (racine du repo) — lecteur avec waveform zoomable,
  commentaires ancrés en temps, enregistrement micro, édition de sections.
- **Mobile** : app Flutter (`mobile/`) — même backend, lecteur global,
  auth email/mot de passe.
- **Backend** : Supabase (Postgres + Auth + Storage + Realtime), schéma dans
  `supabase/schema.sql`.

## Modèle

Backline est **open source (AGPL-3.0)** et proposera un hébergement cloud :
une offre gratuite (self-host ou cloud limité) et une offre Pro payante par
groupe. Le code reste librement réutilisable selon les termes de la licence.

## Self-host (aperçu)

```bash
docker compose up -d   # Postgres + Supabase self-hosted + app web
```

Voir `supabase/schema.sql` pour le schéma complet (idempotent) et
`docs/APP_FLUTTER.md` pour le plan de l'app mobile.

## Développement

```bash
npm install
npm run dev     # Next.js sur http://localhost:3000
npm test        # tests node (tests/)
npm run lint
```

## Licence

[AGPL-3.0](LICENSE) — © contributeurs de Backline.
