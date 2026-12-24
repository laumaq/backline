import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/supabase.dart';

class Member {
  final String id;
  final String name;
  const Member({required this.id, required this.name});
  factory Member.fromJson(Map<String, dynamic> j) =>
      Member(id: j['id'] as String, name: j['name'] as String);
}

/// Flux d'état d'authentification Supabase.
final authStateProvider = StreamProvider<AuthState>(
  (ref) => supabase.auth.onAuthStateChange,
);

/// Membre lié au compte Auth courant (via members.user_id), ou null.
/// Tous les membres (pour assigner une tâche, etc.).
final membersListProvider = FutureProvider<List<Member>>((ref) async {
  if (supabase.auth.currentUser == null) return [];
  final rows = await supabase
      .from('members')
      .select('id, name')
      .eq('group_id', await currentGroupId())
      .order('name');
  return (rows as List)
      .map((r) => Member.fromJson(r as Map<String, dynamic>))
      .toList();
});

final memberProvider = FutureProvider<Member?>((ref) async {
  final user = supabase.auth.currentUser;
  if (user == null) return null;
  final rows = await supabase
      .from('members')
      .select('id, name')
      .eq('user_id', user.id)
      .limit(1);
  if (rows.isEmpty) return null;
  return Member.fromJson(rows.first as Map<String, dynamic>);
});
