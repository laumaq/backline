import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/group_scope.dart';
import '../../core/supabase.dart';
import '../../core/widgets/app_logo.dart';
import '../../l10n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import 'auth_providers.dart';

class GroupInfo {
  final String id;
  final String name;
  final String? slug;
  final String plan;
  const GroupInfo({
    required this.id,
    required this.name,
    required this.slug,
    required this.plan,
  });
  factory GroupInfo.fromJson(Map<String, dynamic> j) => GroupInfo(
        id: j['id'] as String,
        name: j['name'] as String,
        slug: j['slug'] as String?,
        plan: (j['plan'] as String?) ?? 'free',
      );
}

/// Provider : groupes de l'utilisateur courant (RPC my_group_ids + table groups).
final myGroupsProvider = FutureProvider<List<GroupInfo>>((ref) async {
  final ids = await myGroupIds();
  if (ids.isEmpty) return [];
  final rows = await supabase
      .from('groups')
      .select('id, name, slug, plan')
      .filter('id', 'in', '(${ids.map((e) => '"$e"').join(',')})')
      .order('created_at');
  return (rows as List)
      .map((r) => GroupInfo.fromJson(r as Map<String, dynamic>))
      .toList();
});

/// Écran « Mes groupes » : picker (cercle logo + nom) + création d'un groupe.
/// Sans aucun groupe, affiche directement le formulaire de création.
class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key});
  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  String? _activeId;
  bool _busy = false;
  String? _error;
  final _nameCtrl = TextEditingController();
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    currentGroupId().then((g) {
      if (mounted) setState(() => _activeId = g);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _select(GroupInfo g) async {
    await setActiveGroup(g.id);
    if (mounted) setState(() => _activeId = g.id);
    if (mounted) context.go('/');
  }

  Future<void> _create() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw StateError('non authentifié');
      var slug = slugify(name);
      for (var i = 2;; i++) {
        final clash = await supabase
            .from('groups')
            .select('id')
            .eq('slug', slug)
            .maybeSingle();
        if (clash == null) break;
        slug = '$slug-$i';
      }
      final inserted = await supabase
          .from('groups')
          .insert({'name': name, 'slug': slug, 'plan': 'free'})
          .select('id')
          .single();
      final gid = inserted['id'] as String;
      await supabase.from('group_members').upsert({
        'group_id': gid,
        'user_id': user.id,
        'role': 'owner',
      });
      // lien principal members.user_id si aucun
      final existing = await supabase
          .from('members')
          .select('id')
          .eq('user_id', user.id)
          .maybeSingle();
      if (existing == null) {
        await supabase.from('members').insert({
          'name': user.email?.split('@').first ?? 'Membre',
          'user_id': user.id,
          'group_id': gid,
        });
      }
      ref.invalidate(myGroupsProvider);
      ref.invalidate(memberProvider);
      await setActiveGroup(gid);
      if (mounted) context.go('/');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final groups = ref.watch(myGroupsProvider);
    final member = ref.watch(memberProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.groupsTitle)),
      body: groups.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (list) {
          if (list.isEmpty || _creating) {
            // Premier groupe : formulaire pleine page.
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppLogo(size: 56),
                  const SizedBox(height: 16),
                  Text(
                    l.groupsCreateFirst,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    member.value == null ? l.groupsNotLinked : l.groupsCreateHint,
                    style: TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: l.groupsNamePh,
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _create(),
                  ),
                  const SizedBox(height: 12),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(_error!, style: const TextStyle(color: Colors.red)),
                    ),
                  FilledButton.icon(
                    onPressed: _busy ? null : _create,
                    icon: const Icon(Icons.add),
                    label: Text(l.groupsCreate),
                  ),
                ],
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l.groupsMyGroups,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final g in list)
                    _GroupCircle(
                      group: g,
                      active: g.id == _activeId,
                      onTap: () => _select(g),
                    ),
                  _NewGroupCard(onTap: () => setState(() => _creating = true)),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _GroupCircle extends StatelessWidget {
  final GroupInfo group;
  final bool active;
  final VoidCallback onTap;
  const _GroupCircle({
    required this.group,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 110,
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? AppColors.primary : AppColors.surfaceContainer,
                border: Border.all(
                  color: active ? AppColors.primary : AppColors.muted,
                  width: active ? 3 : 1,
                ),
              ),
              child: const Center(child: AppLogo(size: 36)),
            ),
            const SizedBox(height: 8),
            Text(
              group.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? AppColors.primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewGroupCard extends StatelessWidget {
  final VoidCallback onTap;
  const _NewGroupCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 110,
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.primary,
                  width: 2,
                  style: BorderStyle.solid,
                ),
              ),
              child: const Icon(Icons.add, size: 32, color: AppColors.primary),
            ),
            const SizedBox(height: 8),
            Text(
              l.groupsNew,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
