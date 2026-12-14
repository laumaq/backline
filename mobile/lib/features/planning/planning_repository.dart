// ---------------------------------------------------------------------------
// Planning : répétitions & concerts (miroir web /planning), realtime.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';

class Rehearsal {
  final String id;
  final String? title;
  final String startsAt;
  final String? place;
  final String? notes;
  const Rehearsal({
    required this.id,
    this.title,
    required this.startsAt,
    this.place,
    this.notes,
  });
  factory Rehearsal.fromJson(Map<String, dynamic> j) => Rehearsal(
    id: j['id'] as String,
    title: j['title'] as String?,
    startsAt: j['starts_at'] as String,
    place: j['place'] as String?,
    notes: j['notes'] as String?,
  );
}

class PlanningEvent {
  final String id;
  final String name;
  final String startsAt;
  final String? place;
  final String? setlistId;
  final String? setlistName;
  final String? notes;
  const PlanningEvent({
    required this.id,
    required this.name,
    required this.startsAt,
    this.place,
    this.setlistId,
    this.setlistName,
    this.notes,
  });
  factory PlanningEvent.fromJson(Map<String, dynamic> j) => PlanningEvent(
    id: j['id'] as String,
    name: j['name'] as String,
    startsAt: j['starts_at'] as String,
    place: j['place'] as String?,
    setlistId: j['setlist_id'] as String?,
    setlistName: (j['setlist'] as Map?)?['name'] as String?,
    notes: j['notes'] as String?,
  );
}

class PlanningRepository {
  Future<List<Rehearsal>> fetchRehearsals() async {
    final rows = await supabase
        .from('rehearsals')
        .select('id, title, starts_at, place, notes')
        .order('starts_at', ascending: true);
    return (rows as List)
        .map((r) => Rehearsal.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<List<PlanningEvent>> fetchEvents() async {
    final rows = await supabase
        .from('events')
        .select(
          'id, name, starts_at, place, setlist_id, notes, '
          'setlist:setlists!events_setlist_id_fkey(name)',
        )
        .order('starts_at', ascending: true);
    return (rows as List)
        .map((r) => PlanningEvent.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Stream<List<Rehearsal>> watchRehearsals() =>
      _watch('rehearsals', fetchRehearsals);
  Stream<List<PlanningEvent>> watchEvents() => _watch('events', fetchEvents);

  Stream<List<T>> _watch<T>(String table, Future<List<T>> Function() fetcher) {
    final controller = StreamController<List<T>>();
    late RealtimeChannel channel;
    controller.onListen = () async {
      controller.add(await fetcher());
      channel = supabase.channel('planning-$table').on(
        'postgres_changes',
        PostgresChangeFilter(event: '*', schema: 'public', table: table),
        (_) async {
          if (!controller.isClosed) controller.add(await fetcher());
        },
      ).subscribe();
    };
    controller.onCancel = () => supabase.removeChannel(channel);
    return controller.stream;
  }

  Future<void> addRehearsal({
    String? title,
    required DateTime startsAt,
    String? place,
    String? notes,
  }) => supabase.from('rehearsals').insert({
    'title': title,
    'starts_at': startsAt.toIso8601String(),
    'place': place,
    'notes': notes,
  });

  Future<void> addEvent({
    required String name,
    required DateTime startsAt,
    String? place,
    String? setlistId,
    String? notes,
  }) => supabase.from('events').insert({
    'name': name,
    'starts_at': startsAt.toIso8601String(),
    'place': place,
    'setlist_id': setlistId,
    'notes': notes,
  });

  Future<void> removeRehearsal(String id) =>
      supabase.from('rehearsals').delete().eq('id', id);
  Future<void> removeEvent(String id) =>
      supabase.from('events').delete().eq('id', id);
}
