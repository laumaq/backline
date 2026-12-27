// ---------------------------------------------------------------------------
// Partitions écrites (scores) : CRUD sur la table scores (data JSON), scopé
// groupe via withGroupId, avec flux realtime comme les partitions fichier.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/score_synth.dart';
import '../../core/supabase.dart';

class Score {
  final String id;
  final String? trackId;
  final String title;
  final ScoreData data;
  final String updatedAt;
  const Score({
    required this.id,
    this.trackId,
    required this.title,
    required this.data,
    required this.updatedAt,
  });
  factory Score.fromJson(Map<String, dynamic> j) => Score(
        id: j['id'] as String,
        trackId: j['track_id'] as String?,
        title: j['title'] as String,
        data: ScoreData.fromJson((j['data'] as Map).cast<String, dynamic>()),
        updatedAt: j['updated_at'] as String? ?? j['created_at'] as String,
      );
}

class ScoresRepository {
  Future<List<Score>> fetch() async {
    final rows = await supabase
        .from('scores')
        .select('id, track_id, title, data, updated_at, created_at')
        .order('updated_at', ascending: false);
    return (rows as List)
        .map((r) => Score.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Stream<List<Score>> watch() {
    final controller = StreamController<List<Score>>();
    RealtimeChannel? channel;
    controller.onListen = () async {
      controller.add(await fetch());
      channel = supabase
          .channel('scores')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'scores',
            callback: (_) async => controller.add(await fetch()),
          )
          .subscribe();
    };
    controller.onCancel = () {
      if (channel != null) supabase.removeChannel(channel!);
    };
    return controller.stream;
  }

  Future<String> upsert({
    String? id,
    String? trackId,
    required String title,
    required ScoreData data,
  }) async {
    final row = await withGroupId({
      if (id != null) 'id': id,
      'track_id': trackId,
      'title': title,
      'data': data.toJson(),
      'updated_at': DateTime.now().toIso8601String(),
    });
    final res = await supabase.from('scores').upsert(row).select('id').single();
    return res['id'] as String;
  }

  Future<void> remove(String id) async {
    await supabase.from('scores').delete().eq('id', id);
  }
}
