import 'supabase.dart';

/// group_id du groupe du membre courant, mis en cache par utilisateur.
///
/// RÈGLE DU PROJET : toute insertion mobile dans une table qui porte un
/// group_id DOIT le passer explicitement via ce helper. Les valeurs par
/// défaut SQL sur group_id ont été supprimées du cloud : sans cela, les
/// lignes partiraient avec group_id NULL (invisibles/orphelines).
String? _cachedGroupId;
String? _cachedUserId;

Future<String> currentGroupId() async {
  final user = supabase.auth.currentUser;
  if (user == null) {
    throw StateError('currentGroupId: aucune session authentifiée');
  }
  if (_cachedGroupId != null && _cachedUserId == user.id) {
    return _cachedGroupId!;
  }
  final rows = await supabase
      .from('members')
      .select('group_id')
      .eq('user_id', user.id)
      .limit(1);
  final gid = rows.isEmpty ? null : rows.first['group_id'] as String?;
  if (gid == null) {
    throw StateError('currentGroupId: membre sans groupe (user ${user.id})');
  }
  _cachedUserId = user.id;
  _cachedGroupId = gid;
  return gid;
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
