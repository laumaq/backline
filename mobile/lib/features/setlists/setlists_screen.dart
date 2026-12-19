// Écran /setlists : liste des setlists + création (miroir web).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/app_drawer.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/states.dart';
import 'setlists_repository.dart';

final setlistsProvider = FutureProvider<List<Setlist>>(
  (ref) => SetlistsRepository().fetchAll(),
);

class SetlistsScreen extends ConsumerStatefulWidget {
  const SetlistsScreen({super.key});

  @override
  ConsumerState<SetlistsScreen> createState() => _SetlistsScreenState();
}

class _SetlistsScreenState extends ConsumerState<SetlistsScreen> {
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_name.text.trim().isEmpty && !_busy) {
      setState(() => _busy = true);
      final id = await SetlistsRepository().create(_name.text.trim());
      if (!mounted) return;
      setState(() => _busy = false);
      _name.clear();
      ref.invalidate(setlistsProvider);
      context.push('/setlists/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final setlists = ref.watch(setlistsProvider);
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        leading: const MenuButton(),
        title: const Text('Setlists'),
      ),
      body: setlists.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: ErrorBox(message: 'Erreur : $e')),
        data: (list) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Nom de la setlist',
                      prefixIcon: Icon(Icons.playlist_add),
                    ),
                    onSubmitted: (_) => _create(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _create,
                  child: const Text('Créer'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (list.isEmpty)
              const EmptyState(
                icon: Icons.playlist_play,
                message: 'Aucune setlist pour l’instant.',
              ),
            for (final s in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const IconBadge(
                    icon: Icons.playlist_play,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    s.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'créée le ${frDate(s.createdAt.substring(0, 10))}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/setlists/${s.id}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
