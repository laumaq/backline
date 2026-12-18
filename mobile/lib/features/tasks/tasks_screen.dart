// Écran /tasks : to-do du groupe (miroir web /tasks) — assigné, morceau lié,
// échéance, statut en un tap, realtime.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/app_drawer.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../auth/auth_providers.dart';
import '../tracks/tracks_list_screen.dart';
import 'tasks_repository.dart';

const _statusLabels = {
  'todo': 'À faire',
  'in_progress': 'En cours',
  'done': 'Fait',
};

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  String _statusFilter = 'all';
  String _assigneeFilter = 'all';

  final _title = TextEditingController();
  final _description = TextEditingController();
  String? _assigneeId;
  String? _trackId;
  DateTime? _dueDate;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_title.text.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    await TasksRepository().add(
      title: _title.text.trim(),
      description: _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      assigneeId: _assigneeId,
      trackId: _trackId,
      dueDate: _dueDate?.toIso8601String().substring(0, 10),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _title.clear();
      _description.clear();
      _assigneeId = null;
      _trackId = null;
      _dueDate = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(membersListProvider);
    final tracks = ref.watch(tracksProvider);

    final bl = Theme.of(context).extension<BacklineTheme>()!;
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(leading: const MenuButton(), title: const Text('Tâches')),
      body: StreamBuilder<List<Task>>(
        stream: TasksRepository().watch(),
        builder: (context, snap) {
          final tasks = snap.data ?? [];
          final visible = tasks.where((t) {
            if (_statusFilter != 'all' && t.status != _statusFilter)
              return false;
            if (_assigneeFilter != 'all' && t.assigneeId != _assigneeFilter) {
              return false;
            }
            return true;
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final s in ['all', 'todo', 'in_progress', 'done'])
                    ChoiceChip(
                      label: Text(
                        s == 'all'
                            ? 'Toutes'
                            : '${_statusLabels[s]} (${tasks.where((t) => t.status == s).length})',
                      ),
                      selected: _statusFilter == s,
                      onSelected: (_) => setState(() => _statusFilter = s),
                    ),
                  DropdownButton<String>(
                    value: _assigneeFilter,
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem(value: 'all', child: Text('Tous')),
                      for (final m in members.valueOrNull ?? [])
                        DropdownMenuItem(value: m.id, child: Text(m.name)),
                    ],
                    onChanged: (v) =>
                        setState(() => _assigneeFilter = v ?? 'all'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      TextField(
                        controller: _title,
                        decoration: const InputDecoration(
                          labelText: 'Nouvelle tâche',
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _create(),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _description,
                        decoration: const InputDecoration(
                          labelText: 'Description (opt.)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _assigneeId,
                              decoration: const InputDecoration(
                                labelText: 'Assigné à',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('Non assigné'),
                                ),
                                for (final m in members.valueOrNull ?? [])
                                  DropdownMenuItem(
                                    value: m.id,
                                    child: Text(m.name),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _assigneeId = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _trackId,
                              decoration: const InputDecoration(
                                labelText: 'Morceau',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('Aucun'),
                                ),
                                for (final t in tracks.valueOrNull ?? [])
                                  DropdownMenuItem(
                                    value: t.id,
                                    child: Text(
                                      t.title,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _trackId = v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final d = await showDatePicker(
                                context: context,
                                initialDate: _dueDate ?? DateTime.now(),
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2100),
                              );
                              if (d != null) setState(() => _dueDate = d);
                            },
                            icon: const Icon(Icons.calendar_today),
                            label: Text(
                              _dueDate == null
                                  ? 'Échéance'
                                  : frDate(
                                      _dueDate!.toIso8601String().substring(
                                        0,
                                        10,
                                      ),
                                    ),
                            ),
                          ),
                          if (_dueDate != null) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: () => setState(() => _dueDate = null),
                              icon: const Icon(Icons.clear),
                            ),
                          ],
                          const Spacer(),
                          FilledButton(
                            onPressed: _busy ? null : _create,
                            child: const Text('Ajouter'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (snap.connectionState == ConnectionState.waiting &&
                  tasks.isEmpty)
                const Center(child: CircularProgressIndicator())
              else if (visible.isEmpty)
                const Text('Aucune tâche ici.')
              else
                for (final t in visible)
                  Card(
                    child: ListTile(
                      leading: IconButton(
                        onPressed: () async {
                          try {
                            await TasksRepository().setStatus(
                              t.id,
                              Task.nextStatus[t.status] ?? 'todo',
                            );
                            // Rafraîchit la liste (le realtime n'est pas actif).
                            if (mounted) setState(() {});
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Maj impossible : $e')),
                              );
                            }
                          }
                        },
                        icon: Icon(
                          t.status == 'done'
                              ? Icons.check_circle
                              : t.status == 'in_progress'
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: t.status == 'done'
                              ? bl.success
                              : t.status == 'in_progress'
                              ? bl.warning
                              : bl.muted,
                        ),
                        tooltip:
                            'Statut suivant : '
                            '${_statusLabels[Task.nextStatus[t.status]]}',
                      ),
                      title: Text(
                        t.title,
                        style: TextStyle(
                          decoration: t.status == 'done'
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      subtitle: Text(
                        '${t.assigneeName ?? 'Non assigné'}'
                        '${t.trackTitle != null ? ' · ${t.trackTitle}' : ''}'
                        '${t.dueDate != null ? ' · éch. ${frDate(t.dueDate!)}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      trailing: IconButton(
                        onPressed: () async {
                          try {
                            await TasksRepository().remove(t.id);
                            if (mounted) setState(() {});
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Suppression impossible : $e')),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.delete_outline, size: 20),
                      ),
                      onTap: t.trackId != null
                          ? () => context.push('/tracks/${t.trackId}')
                          : null,
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
