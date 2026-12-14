# Tour de revue — 2026-12-04 (web + app Flutter)

Relecture du portail et de l'app après les dernières livraisons. Constat :
l'app rattrape le web sur record/edit/upload, mais il reste des écarts clairs.

## Livré dans ce tour
- **Upload fichier audio dans l'app** (`/upload`, `file_picker`) — le web l'avait déjà (`/upload`).
- **Renommage d'un morceau** : web (page track, option « toutes les versions du
  titre ») et app (dialogue ✏️ sur chaque version).

## Écarts app ↔ web (à combler, par ordre d'impact)

| Fonction | Web | App | Priorité |
|---|---|---|---|
| Détail morceau (waveform `peaks`, zoom, lecture) | ✅ | ❌ (liste + lecteur inline seul) | haute |
| Commentaires ancrés + realtime + filtres | ✅ | ❌ | haute |
| Setlists (liste, détail, réordonnancement) | ✅ | ❌ | haute |
| Tâches (`/tasks`, PR #6) | ✅ | ❌ | moyenne |
| Planning répètes/concerts (`/planning`, PR #6) | ✅ | ❌ | moyenne |
| Upload fichier | ✅ | ✅ (ce tour) | fait |
| Enregistrement micro / édition sections | ✅ | ✅ | fait |
| Renommer un morceau | ✅ (ce tour) | ✅ (ce tour) | fait |
| Recherche/filtres sur la liste | ✅ (PR #6) | ❌ | moyenne |
| Tonalité/capo/tags | ✅ (PR #6) | ❌ (modèle Track à étendre) | moyenne |
| Édition structure (sections) | ✅ | ❌ | basse |

## Améliorations web à prévoir
- Suppression d'une version (avec ses commentaires) — sécurité : demander confirmation + avertir si dans une setlist.
- Export des commentaires d'un morceau (.txt), recherche plein texte dans les commentaires.
- Page track : bouton « écouter la version précédente enchaînée » (A/B déjà présent, mais pas de lecture enchaînée).
- Vérifier que `peaks` est bien calculé à l'upload (sinon la waveform mobile restera vide) — à contrôler dans `src/lib/trackUpload.ts`.
- Notifications (email via edge function, badge « non lus ») — voir docs/IDEES.md.
- Vue « morceaux par tag/tonalité » dédiée (la home filtre déjà, PR #6).

## Améliorations app à prévoir
- TrackDetailScreen : waveform depuis `tracks.peaks` (zoom multi-résolution), commentaires ancrés, realtime, switch de version avec position conservée.
- SetlistsScreen + SetlistDetailScreen (ReorderableListView, durée totale, tonalité/capo).
- TasksScreen + PlanningScreen (miroir PR #6) + export .ics via share_plus.
- Recherche + filtres sur la liste des morceaux.
- Suppression de version, renommage « toutes les versions » (comme le web).
- Cache offline (just_audio CachingAudioSource) ; partage de version (share_plus).
- Notifications push (FCM/APNs) pour commentaires/tâches/répètes.
- Deep links (go_router) pour ouvrir directement un morceau/commentaire partagé.

## Ordre proposé
1. TrackDetailScreen (waveform + commentaires) — plus grosse valeur à la répète.
2. Setlists mobile.
3. Tasks + Planning mobile (miroir PR #6 web).
4. Recherche/filtres + suppression/renommage groupé.
5. Offline, partage, notifications.
