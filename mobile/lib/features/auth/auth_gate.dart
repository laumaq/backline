import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase.dart';
import '../tracks/tracks_list_screen.dart';
import 'auth_providers.dart';
import 'login_screen.dart';

/// Garde d'authentification : session valide + membre lié -> home,
/// sinon écran de connexion.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);
    return auth.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        body: Center(child: Text('Erreur auth : $e')),
      ),
      data: (state) {
        if (state.session == null) return const LoginScreen();
        final member = ref.watch(memberProvider);
        return member.when(
          loading: () => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Scaffold(
            body: Center(child: Text('Erreur membre : $e')),
          ),
          data: (m) => m == null
              ? _NotLinkedScreen(userId: supabase.auth.currentUser?.id ?? '')
              : const TracksListScreen(),
        );
      },
    );
  }
}

/// Compte Auth existe mais aucun membre n'y est lié (colonne members.user_id).
class _NotLinkedScreen extends StatelessWidget {
  final String userId;
  const _NotLinkedScreen({required this.userId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Compte non lié')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ton compte est connecté, mais aucun membre du groupe n\'y est '
              'associé (colonne members.user_id).',
            ),
            const SizedBox(height: 12),
            SelectableText('user_id : $userId'),
            const SizedBox(height: 12),
            const Text(
              'Demande à l\'admin de faire :\n'
              'update members set user_id = \'<ton user_id>\' where id = \'<member_id>\';',
            ),
            const Spacer(),
            OutlinedButton(
              onPressed: () => supabase.auth.signOut(),
              child: const Text('Se déconnecter'),
            ),
          ],
        ),
      ),
    );
  }
}
