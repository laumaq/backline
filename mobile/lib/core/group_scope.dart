import 'package:shared_preferences/shared_preferences.dart';

import 'supabase.dart';

/// Gestion du tenant actif (multi-groupes), alignée sur le web :
/// - la liste des groupes de l'utilisateur vient du RPC `my_group_ids()`
///   (même source de vérité que les policies RLS « tenant » du web) ;
/// - le groupe actif est persisté localement (SharedPreferences) et restauré
///   au démarrage s'il est toujours valide.
///
/// RÈGLE DU PROJET : toute insertion mobile dans une table qui porte un
/// group_id DOIT le passer explicitement via ce helper. Les valeurs par
/// défaut SQL sur group_id ont été supprimées du cloud : sans cela, les
/// lignes partiraient avec group_id NULL (invisibles/orphelines).
String? _cachedGroupId;
String? _cachedUserId;

/// Clé SharedPreferences du groupe actif.
const kActiveGroupKey = 'backline.active_group';

/// Groupes de l'utilisateur Auth courant (group_members ∪ members.group_id),
/// via le RPC commun my_group_ids().
Future<List<String>> myGroupIds() async {
  final user = supabase.auth.currentUser;
  if (user == null) return [];
  final res = await supabase.rpc('my_group_ids');
  return (res as List).map((e) => e as String).toList();
}

/// group_id du groupe actif du membre courant.
/// Lance StateError si l'utilisateur n'a aucun groupe.
Future<String> currentGroupId() async {
  final user = supabase.auth.currentUser;
  if (user == null) {
    throw StateError('currentGroupId: aucune session authentifiée');
  }
  if (_cachedGroupId != null && _cachedUserId == user.id) {
    return _cachedGroupId!;
  }
  final ids = await myGroupIds();
  if (ids.isEmpty) {
    throw StateError('currentGroupId: aucun groupe (user ${user.id})');
  }
  // Restaure le groupe actif persisté s'il est toujours valide, sinon le 1er.
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString(kActiveGroupKey);
  final gid = (saved != null && ids.contains(saved)) ? saved : ids.first;
  _cachedUserId = user.id;
  _cachedGroupId = gid;
  return gid;
}

/// Change le groupe actif (persisté) et invalide le cache.
Future<void> setActiveGroup(String groupId) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(kActiveGroupKey, groupId);
  _cachedGroupId = groupId;
  _cachedUserId = supabase.auth.currentUser?.id;
}

/// Invalide les caches (déconnexion / changement de compte).
void clearGroupCache() {
  _cachedGroupId = null;
  _cachedUserId = null;
}

/// Ajoute group_id à une ligne d'insert/upsert si absente.
Future<Map<String, dynamic>> withGroupId(Map<String, dynamic> row) async {
  if (row.containsKey('group_id')) return row;
  return {...row, 'group_id': await currentGroupId()};
}

/// Variante pour une liste de lignes (insert multiple).
Future<List<Map<String, dynamic>>> withGroupIdAll(
  List<Map<String, dynamic>> rows,
) async {
  final gid = await currentGroupId();
  return rows
      .map((r) => r.containsKey('group_id') ? r : {...r, 'group_id': gid})
      .toList();
}
