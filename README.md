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

## Self-host

Stack complète en une commande (Supabase self-hosted + app web) :

```bash
cp .env.example .env && ./scripts/generate-keys.sh >> .env
docker compose up -d     # app sur http://localhost:3000, API sur :8000
```

Guide détaillé (backups, Studio, TLS, mises à jour) : [docs/SELF-HOST.md](docs/SELF-HOST.md).
Le schéma complet (idempotent) est dans `supabase/schema.sql`, le plan de l'app
mobile dans `docs/APP_FLUTTER.md`.

## Lancement du cloud (SaaS)

Paiement par Paddle (voir [docs/PAIEMENT.md](docs/PAIEMENT.md)) : Pro à 8 €/mois
ou 80 €/an par groupe, sans publicité. La checklist de mise en production —
TVA, domaine, webhook live, état de chaque brique — est dans
[docs/LAUNCH.md](docs/LAUNCH.md). Landing publique : `/landing`, tarifs : `/pricing`. Guide utilisateur :
[docs/USER_GUIDE.md](docs/USER_GUIDE.md), publication mobile :
[docs/STORES.md](docs/STORES.md). Conformité légale/RGPD :
[docs/LEGAL.md](docs/LEGAL.md), pages publiques `/legal`, `/privacy`, `/terms`.

## Développement

```bash
npm install
npm run dev     # Next.js sur http://localhost:3000
npm test        # tests node (tests/)
npm run lint
```

## Licence

[AGPL-3.0](LICENSE) — © contributeurs de Backline. Gouvernance du projet
(mainteneur, rôles, modération du forum) : [GOVERNANCE.md](GOVERNANCE.md).
