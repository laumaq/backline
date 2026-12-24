// ---------------------------------------------------------------------------
// Tâches du groupe (miroir web /tasks) : assigné, morceau lié, échéance,
// statut, realtime.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/notifications.dart';
import '../../core/supabase.dart';

class Task {
  final String id;
  final String title;
  final String? description;
  final String status; // todo | in_progress | done
  final String? assigneeId;
  final String? assigneeName;
  final String? trackId;
  final String? trackTitle;
  final String? dueDate;
  final String createdAt;

  const Task({
    required this.id,
    required this.title,
    this.description,
    required this.status,
    this.assigneeId,
    this.assigneeName,
    this.trackId,
    this.trackTitle,
    this.dueDate,
    required this.createdAt,
  });

  factory Task.fromJson(Map<String, dynamic> j) => Task(
    id: j['id'] as String,
    title: j['title'] as String,
    description: j['description'] as String?,
    status: j['status'] as String,
    assigneeId: j['assignee_id'] as String?,
    assigneeName: (j['assignee'] as Map?)?['name'] as String?,
    trackId: j['track_id'] as String?,
    trackTitle: (j['track'] as Map?)?['title'] as String?,
    dueDate: j['due_date'] as String?,
    createdAt: j['created_at'] as String,
  );

  static const nextStatus = {
    'todo': 'in_progress',
    'in_progress': 'done',
    'done': 'todo',
  };
}

class TasksRepository {
  static const _select = '''id, title, description, status, assignee_id,
      track_id, due_date, created_at,
      assignee:members!tasks_assignee_id_fkey(name),
      track:tracks!tasks_track_id_fkey(title)''';

  Future<List<Task>> fetch() async {
    final rows = await supabase
        .from('tasks')
        .select(_select)
        .eq('group_id', await currentGroupId())
        .order('status', ascending: true)
        .order('due_date', ascending: true, nullsFirst: false)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((r) => Task.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Stream<List<Task>> watch() {
    final controller = StreamController<List<Task>>();
    RealtimeChannel? channel;
    controller.onListen = () async {
      controller.add(await fetch());
      channel = supabase.channel('tasks').onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'tasks',
        callback: (_) async {
          if (!controller.isClosed) controller.add(await fetch());
        },
      ).subscribe();
    };
    controller.onCancel = () { final c = channel; if (c != null) supabase.removeChannel(c); };
    return controller.stream;
  }

  Future<void> add({
    required String title,
    String? description,
    String? assigneeId,
    String? trackId,
    String? dueDate,
  }) async {
    await supabase.from('tasks').insert(await withGroupId({
      'title': title,
      'description': description,
      'assignee_id': assigneeId,
      'track_id': trackId,
      'due_date': dueDate,
      'status': 'todo',
    }));
    // Notification (au seul assigné si renseigné), selon les préférences.
    try {
      await notify(
        'task',
        'Nouvelle tâche : $title',
        description,
        '/tasks',
        only: assigneeId != null ? [assigneeId] : null,
        actorId: await currentMemberId(),
      );
    } catch (_) {}
  }

  Future<void> setStatus(String id, String status) => supabase
      .from('tasks')
      .update({
        'status': status,
        'updated_at': DateTime.now().toIso8601String(),
      })
      .eq('id', id);

  Future<void> remove(String id) =>
      supabase.from('tasks').delete().eq('id', id);
}
