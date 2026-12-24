// ---------------------------------------------------------------------------
// Planning : répétitions & concerts (miroir web /planning), realtime.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/notifications.dart';
import '../../core/polls.dart';
import '../../core/recurrence.dart';
import '../../core/supabase.dart';

class AvailabilityPoll {
  final String id;
  final String question;
  final String? closesAt;
  final String createdAt;
  final List<PollVote> votes;
  const AvailabilityPoll({
    required this.id,
    required this.question,
    this.closesAt,
    required this.createdAt,
    this.votes = const [],
  });
  factory AvailabilityPoll.fromJson(Map<String, dynamic> j) => AvailabilityPoll(
    id: j['id'] as String,
    question: j['question'] as String,
    closesAt: j['closes_at'] as String?,
    createdAt: j['created_at'] as String,
    votes: ((j['votes'] as List?) ?? [])
        .map((v) => PollVote.fromJson(v as Map<String, dynamic>))
        .toList(),
  );
}

class Attendee {
  final String memberId;
  final String memberName;
  final String status;
  const Attendee({required this.memberId, required this.memberName, required this.status});
  factory Attendee.fromJson(Map<String, dynamic> j) => Attendee(
    memberId: j['member_id'] as String,
    memberName: (j['member'] as Map?)?['name'] as String? ?? '?',
    status: j['status'] as String,
  );
}

class Rehearsal {
  final String id;
  final String? title;
  final String startsAt;
  final String? place;
  final String? notes;
  final String kind;
  final List<Attendee> attendees;
  final String? seriesId;
  final String? recurrence;
  final String? recurrenceUntil;
  final int? recurrenceCount;
  final List<AvailabilityPoll> polls;
  const Rehearsal({
    required this.id,
    this.title,
    required this.startsAt,
    this.place,
    this.notes,
    this.kind = 'rehearsal',
    this.attendees = const [],
    this.seriesId,
    this.recurrence,
    this.recurrenceUntil,
    this.recurrenceCount,
    this.polls = const [],
  });
  factory Rehearsal.fromJson(Map<String, dynamic> j) => Rehearsal(
    id: j['id'] as String,
    title: j['title'] as String?,
    startsAt: j['starts_at'] as String,
    place: j['place'] as String?,
    notes: j['notes'] as String?,
    kind: (j['kind'] as String?) ?? 'rehearsal',
    seriesId: j['series_id'] as String?,
    recurrence: j['recurrence'] as String?,
    recurrenceUntil: j['recurrence_until'] as String?,
    recurrenceCount: j['recurrence_count'] as int?,
    attendees: ((j['attendees'] as List?) ?? [])
        .map((a) => Attendee.fromJson(a as Map<String, dynamic>))
        .toList(),
    polls: ((j['polls'] as List?) ?? [])
        .map((p) => AvailabilityPoll.fromJson(p as Map<String, dynamic>))
        .toList(),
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
  final String kind;
  final List<Attendee> attendees;
  final List<AvailabilityPoll> polls;
  const PlanningEvent({
    required this.id,
    required this.name,
    required this.startsAt,
    this.place,
    this.setlistId,
    this.setlistName,
    this.notes,
    this.kind = 'concert',
    this.attendees = const [],
    this.polls = const [],
  });
  factory PlanningEvent.fromJson(Map<String, dynamic> j) => PlanningEvent(
    id: j['id'] as String,
    name: j['name'] as String,
    startsAt: j['starts_at'] as String,
    place: j['place'] as String?,
    setlistId: j['setlist_id'] as String?,
    setlistName: (j['setlist'] as Map?)?['name'] as String?,
    notes: j['notes'] as String?,
    kind: (j['kind'] as String?) ?? 'concert',
    attendees: ((j['attendees'] as List?) ?? [])
        .map((a) => Attendee.fromJson(a as Map<String, dynamic>))
        .toList(),
    polls: ((j['polls'] as List?) ?? [])
        .map((p) => AvailabilityPoll.fromJson(p as Map<String, dynamic>))
        .toList(),
  );
}

class PlanningRepository {
  Future<List<Rehearsal>> fetchRehearsals() async {
    final rows = await supabase
        .from('rehearsals')
        .select('id, title, starts_at, place, notes, kind, series_id, recurrence, recurrence_until, recurrence_count, attendees:rehearsal_attendees(member_id, status, member:members!rehearsal_attendees_member_id_fkey(name)), polls:availability_polls(*, votes:poll_votes(member_id, choice, member:members!poll_votes_member_id_fkey(name)))')
        .eq('group_id', await currentGroupId())
        .order('starts_at', ascending: true);
    return (rows as List)
        .map((r) => Rehearsal.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<List<PlanningEvent>> fetchEvents() async {
    final rows = await supabase
        .from('events')
        .select(
          'id, name, starts_at, place, setlist_id, notes, kind, attendees:event_attendees(member_id, status, member:members!event_attendees_member_id_fkey(name)), polls:availability_polls(*, votes:poll_votes(member_id, choice, member:members!poll_votes_member_id_fkey(name))), '
          'setlist:setlists!events_setlist_id_fkey(name)',
        )
        .eq('group_id', await currentGroupId())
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
    RealtimeChannel? channel;
    controller.onListen = () async {
      controller.add(await fetcher());
      channel = supabase.channel('planning-$table').onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) async {
          if (!controller.isClosed) controller.add(await fetcher());
        },
      ).subscribe();
    };
    controller.onCancel = () { final c = channel; if (c != null) supabase.removeChannel(c); };
    return controller.stream;
  }

  /// Crée une répétition ; si récurrence != none, matérialise les
  /// occurrences (tête de série + series_id pour les suivantes).
  Future<void> addRehearsal({
    String? title,
    required DateTime startsAt,
    String? place,
    String? notes,
    String kind = 'rehearsal',
    String recurrence = 'none',
    DateTime? recurrenceUntil,
    int? recurrenceCount,
  }) async {
    final head = await supabase
        .from('rehearsals')
        .insert(await withGroupId({
          'title': title,
          'starts_at': startsAt.toIso8601String(),
          'place': place,
          'notes': notes,
          'kind': kind,
          'recurrence': recurrence,
          'recurrence_until': recurrenceUntil?.toIso8601String().substring(0, 10),
          'recurrence_count': recurrenceCount,
        }))
        .select('id')
        .single();
    final headId = head['id'] as String;
    if (recurrence == 'none') return;
    final dates = expandRecurrence(
      startsAt,
      recurrence,
      until: recurrenceUntil,
      count: recurrenceCount,
    );
    for (final d in dates.skip(1)) {
      await supabase.from('rehearsals').insert(await withGroupId({
        'title': title,
        'starts_at': d.toIso8601String(),
        'place': place,
        'notes': notes,
        'kind': kind,
        'series_id': headId,
      }));
    }
    try {
      await notify(
        'event',
        'Répétition : ${title ?? 'sans titre'}',
        '${startsAt.toIso8601String().substring(0, 16)}${place != null ? ' · $place' : ''}',
        '/planning',
        actorId: await currentMemberId(),
      );
    } catch (_) {}
  }

  Future<void> addEvent({
    required String name,
    required DateTime startsAt,
    String? place,
    String? setlistId,
    String? notes,
    String kind = 'concert',
  }) async {
    await supabase.from('events').insert(await withGroupId({
      'name': name,
      'starts_at': startsAt.toIso8601String(),
      'place': place,
      'setlist_id': setlistId,
      'notes': notes,
      'kind': kind,
    }));
    try {
      await notify(
        'event',
        'Événement : $name',
        '${startsAt.toIso8601String().substring(0, 16)}${place != null ? ' · $place' : ''}',
        '/planning',
        actorId: await currentMemberId(),
      );
    } catch (_) {}
  }

  Future<void> setMyAttendance({
    required String memberId,
    String? rehearsalId,
    String? eventId,
    required String status,
  }) async {
    if (rehearsalId != null) {
      await supabase.from('rehearsal_attendees').upsert(await withGroupId({
        'rehearsal_id': rehearsalId,
        'member_id': memberId,
        'status': status,
      }), onConflict: 'rehearsal_id, member_id');
    } else if (eventId != null) {
      await supabase.from('event_attendees').upsert(await withGroupId({
        'event_id': eventId,
        'member_id': memberId,
        'status': status,
      }), onConflict: 'event_id, member_id');
    }
  }

  /// Canal realtime sur les tables de sondage (déclenche un re-fetch des
  /// listes qui embarquent les sondages).
  Stream<void> watchPollChanges() {
    final controller = StreamController<void>();
    RealtimeChannel? c1;
    RealtimeChannel? c2;
    controller.onListen = () {
      void emit() {
        if (!controller.isClosed) controller.add(null);
      }
      c1 = supabase
          .channel('planning-availability_polls')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'availability_polls',
            callback: (_) => emit(),
          )
          .subscribe();
      c2 = supabase
          .channel('planning-poll_votes')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'poll_votes',
            callback: (_) => emit(),
          )
          .subscribe();
    };
    controller.onCancel = () {
      final a = c1, b = c2;
      if (a != null) supabase.removeChannel(a);
      if (b != null) supabase.removeChannel(b);
    };
    return controller.stream;
  }

  Future<void> createPoll({
    String? rehearsalId,
    String? eventId,
    required String question,
    String? memberId,
  }) async {
    await supabase.from('availability_polls').insert(await withGroupId({
      'rehearsal_id': rehearsalId,
      'event_id': eventId,
      'question': question,
      'created_by': memberId,
    }));
    try {
      await notify(
        'poll',
        'Sondage : $question',
        null,
        '/planning',
        actorId: memberId ?? await currentMemberId(),
      );
    } catch (_) {}
  }

  Future<void> votePoll({
    required String pollId,
    required String memberId,
    required String choice,
  }) async => supabase.from('poll_votes').upsert(await withGroupId({
    'poll_id': pollId,
    'member_id': memberId,
    'choice': choice,
  }), onConflict: 'poll_id, member_id');

  Future<void> deletePoll(String pollId) =>
      supabase.from('availability_polls').delete().eq('id', pollId);

  Future<void> removeRehearsal(String id, {bool wholeSeries = false}) {
    if (!wholeSeries) {
      return supabase.from('rehearsals').delete().eq('id', id);
    }
    return supabase
        .from('rehearsals')
        .delete()
        .or('id.eq.$id,series_id.eq.$id');
  }
  Future<void> removeEvent(String id) =>
      supabase.from('events').delete().eq('id', id);
}
