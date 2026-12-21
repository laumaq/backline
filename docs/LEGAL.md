# Aspects légaux & conformité — Backline

État au 2026-12-19. Le service est pensé conforme RGPD pour un éditeur
individuel français, avec les points encore à compléter listés en bas.

## En place (code)

| Exigence | Où | Statut |
|---|---|---|
| Politique de confidentialité | `/privacy` | ✅ |
| CGU (incl. clause de vidange 12 mois) | `/terms` | ✅ |
| Mentions légales | `/legal` | ✅ (SIRET à compléter après TVA) |
| Droit à l'effacement | `/api/account/delete` (suppression compte + groupe si dernier membre) | ✅ |
| Finalités / base légale / durées / sous-traitants documentées | `/privacy` | ✅ |
| Pas de cookies publicitaires / tracking | aucun cookie tiers | ✅ |
| Hébergement UE (Supabase région UE) | self-host ou cloud Supabase UE | ✅ |
| Sous-traitant paiement conforme (Paddle, MoR) | `docs/PAIEMENT.md` | ✅ |
| Limitation des données uploadées (anti stockage générique) | `/api/upload/signed` + `src/lib/uploadPolicy.ts` | ✅ |
| Quotas de stockage par plan (free 1 Go / pro 20 Go) | `supabase/quotas.sql` + colonne `groups.storage_bytes` | ✅ |
| Suppression exigée par les stores | même route `/api/account/delete` | ✅ |
| Logs limités à 30 jours | infra | ✅ |

## Quotas et types de fichiers (anti-abus stockage)

- **Morceaux** (`tracks`) : uniquement des fichiers audio
  (wav, mp3, ogg, flac, m4a, aac, opus, webm, aiff), max 200 Mo par fichier.
- **Partitions** (`partitions`) : PDF, images (png/jpg/webp), GuitarPro
  (.gp3/.gp4/.gp5/.gpx/.gp), PowerTab (.ptb), max 30 Mo par fichier.
- **Quota** : 1 Go (free) / 20 Go (pro) par groupe, suivi en base
  (`groups.storage_bytes`, recalculé par trigger à chaque insert/delete).
- Toute demande de signature d'upload passe par `/api/upload/signed`
  (rate-limité) qui vérifie type + taille + quota **avant** de signer.
- Les groupes free inactifs 12 mois sont supprimés (avec rappels),
  donc le stockage gratuit ne s'accumule pas indéfiniment.

## À compléter avant le lancement public

- [ ] Renseigner le n° de TVA belge (attribué en franchise) et le n° BCE dans `/legal` ; lancer la vérification Paddle live (KYB)
- [ ] Héberger `/privacy`, `/terms`, `/legal` sur le domaine public
- [ ] CNIL : si > seuils, déclaration éventuelle ; désigner un contact RGPD (email déjà en place)
- [ ] Contrat de sous-traitance signé avec l'hébergeur VPS en self-host (Hetzner/OVH : DPA disponible)
- [ ] Registre des activités de traitement (document interne, modèle CNIL)
- [ ] Procédure de notification de violation de données (72 h CNIL) — document interne
