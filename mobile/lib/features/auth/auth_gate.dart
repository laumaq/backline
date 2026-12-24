import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/group_scope.dart';
import '../tracks/tracks_list_screen.dart';
import 'auth_providers.dart';
import 'groups_screen.dart';
import 'login_screen.dart';

/// Garde d'authentification, alignée sur le web (/groups + /[groupId]) :
/// - pas de session -> écran de connexion ;
/// - session mais aucun groupe -> écran de création du premier groupe ;
/// - plusieurs groupes et aucun groupe actif choisi -> picker ;
/// - sinon -> home (le groupe actif est résolu par currentGroupId()).
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);
    return auth.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Erreur auth : $e'))),
      data: (state) {
        if (state.session == null) return const LoginScreen();
        return const _GroupGate();
      },
    );
  }
}

class _GroupGate extends ConsumerStatefulWidget {
  const _GroupGate();
  @override
  ConsumerState<_GroupGate> createState() => _GroupGateState();
}

class _GroupGateState extends ConsumerState<_GroupGate> {
  @override
  void initState() {
    super.initState();
    _resolve();
  }

  int _gen = 0;
  Future<void> _resolve() async {
    final gen = ++_gen;
    try {
      final ids = await myGroupIds();
      if (!mounted || gen != _gen) return;
      if (ids.isEmpty) {
        // Aucun groupe : création du premier (avec indice « compte non lié »).
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const GroupsScreen()),
        );
        return;
      }
      // Groupe actif valide ? (lance aussi la restauration du cache)
      try {
        final gid = await currentGroupId();
        if (!ids.contains(gid)) throw StateError('groupe actif invalide');
        if (!mounted || gen != _gen) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const TracksListScreen()),
        );
      } catch (_) {
        if (!mounted || gen != _gen) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const GroupsScreen()),
        );
      }
    } catch (e) {
      if (!mounted || gen != _gen) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur groupes : $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
