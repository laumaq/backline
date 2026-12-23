# Agent mobile (mobile/)

Règles spécifiques à l'app Flutter. S'appliquent EN PLUS du AGENTS.md racine
(hiérarchie : le fichier le plus proche du fichier édité gagne en cas de
conflit).

## Auth & tenant
- Auth Supabase (flow pkce, core/supabase.dart). Le membre courant est résolu
  via `members.user_id` : `memberProvider` (features/auth/auth_providers.dart)
  et helper `currentMemberId()` (core/notifications.dart).
- **group_id OBLIGATOIRE sur tout insert/upsert** via `currentGroupId()` /
  `withGroupId()` / `withGroupIdAll()` (core/group_scope.dart). Ne jamais
  compter sur une valeur par défaut SQL : elles ont été supprimées du cloud.

## Formats de données
- `comments.timestamp` : texte « m:ss » (ex. "1:14").
- `size_bytes` : pas encore déclaré par le mobile — les uploads mobile ne sont
  pas comptés dans les quotas (chantier ouvert, voir AGENTS.md racine).

## Vérification
- Pas de SDK Flutter garanti sur la machine de dev : toute modif Dart doit être
  validée par `flutter analyze` + `flutter build apk` puis test sur appareil,
  AVANT toute suppression de défaut SQL côté cloud.
