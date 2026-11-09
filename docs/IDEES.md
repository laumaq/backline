# Idées parkées (à reprendre plus tard)

Liste des améliorations identifiées mais non prioritaires pour l'instant.

## Notifications (demande initiale, laissée de côté pour le moment)
- Email quand on est destinataire d'un commentaire (edge function Supabase + `pg_net` + Resend, trigger sur `insert` dans `comments` + junction destinataires).
- Push mobile (FCM/APNs) une fois l'app Flutter en place — rendu possible par Supabase Auth.
- Badge « nouveaux commentaires » par morceau sur la home → table `comment_reads` (member_id, comment_id, read_at).

## App Flutter (plan dans docs/APP_FLUTTER.md à rédiger)
- Pyramide de peaks multi-résolution (colonne `tracks.peaks`, JSON) calculée à l'upload côté web, pour une waveform zoomable façon Audacity sur mobile sans décoder tout le fichier.
- Auth Supabase (magic link) côté app, lien `auth.users` ↔ `members.user_id`, RLS renforcé.

## Web — ergonomie restante
- Home : recherche par titre, tri (date/titre/statut), un seul lecteur `<audio>` actif à la fois.
- Deep-link `?t=83` (timestamp dans l'URL), bouton « copier le lien » sur chaque commentaire, undo après envoi.
- Accessibilité : aria-labels, navigation clavier sur la waveform, pinch-zoom tactile.
- A/B : deux waveforms synchronisées côte à côte pour comparer deux versions.

## Web — fonctionnalités
- Recherche plein texte dans les commentaires, export des commentaires d'un morceau (.txt).
- Bouton « télécharger le fichier audio » sur la page track.
- Admin UI : gestion des membres et des types de commentaires sans SQL.
- Suppression d'une version (avec ses commentaires), renommage de version.
- Setlists : duplication, lecture enchaînée, partage.
- Notes/description + tags sur les morceaux.
- Historique d'écoute / file « à réécouter ».

## Infra
- Passer le bucket `tracks` en privé (signed URLs déjà en place côté code).
- Migration du web vers Supabase Auth (même logique que l'app).
