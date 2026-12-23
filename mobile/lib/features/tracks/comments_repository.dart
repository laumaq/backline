// ---------------------------------------------------------------------------
// Commentaires d'un morceau (ancrés en temps), avec realtime.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/supabase.dart';

class TrackComment {
  final String id;
  final String content;
  final String? timestamp;
  final bool resolved;
  final String createdAt;
  final String? parentId;
  final String? authorId;
  final String? authorName;
  final String? typeName;

  const TrackComment({
    required this.id,
    required this.content,
    this.timestamp,
    this.resolved = false,
    required this.createdAt,
    this.parentId,
    this.authorId,
    this.authorName,
    this.typeName,
  });

  factory TrackComment.fromJson(Map<String, dynamic> j) {
    final types = j['types'] as List?;
    final firstType = types != null && types.isNotEmpty
        ? (types.first as Map)['type'] as Map?
        : null;
    return TrackComment(
      id: j['id'] as String,
      content: j['content'] as String? ?? '',
      timestamp: j['timestamp'] as String?,
      resolved: j['resolved'] as bool? ?? false,
      createdAt: j['created_at'] as String,
      parentId: j['parent_comment_id'] as String?,
      authorId: j['author_id'] as String?,
      authorName: (j['author'] as Map?)?['name'] as String?,
      typeName: firstType?['name'] as String?,
    );
  }
}

class CommentsRepository {
  static const _select = '''id, content, timestamp, resolved, created_at,
      parent_comment_id, author_id,
      author:members!comments_author_id_fkey(name),
      types:comment_types_junction(type:comment_types(name))''';

  Future<List<TrackComment>> fetch(String trackId) async {
    final rows = await supabase
        .from('comments')
        .select(_select)
        .eq('track_id', trackId)
        .order('created_at', ascending: true);
    return (rows as List)
        .map((r) => TrackComment.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> add({
    required String trackId,
    required String authorId,
    required String content,
    String? timestamp,
    String? typeId,
    String? parentId,
  }) async {
    await supabase.from('comments').insert(await withGroupId({
      'track_id': trackId,
      'author_id': authorId,
      'content': content,
      'timestamp': timestamp,
      'parent_comment_id': parentId,
    }));
    if (typeId != null) {
      final row = await supabase
          .from('comments')
          .select('id')
          .eq('track_id', trackId)
          .eq('author_id', authorId)
          .order('created_at', ascending: false)
          .limit(1)
          .single();
      await supabase.from('comment_types_junction').insert(await withGroupId({
        'comment_id': row['id'],
        'type_id': typeId,
      }));
    }
  }

  Future<void> update(String id, String content) => supabase
      .from('comments')
      .update({
        'content': content,
        'updated_at': DateTime.now().toIso8601String(),
      })
      .eq('id', id);

  Future<void> remove(String id) =>
      supabase.from('comments').delete().eq('id', id);

  Future<void> setResolved(String id, bool resolved) =>
      supabase.from('comments').update({'resolved': resolved}).eq('id', id);

  /// Flux des commentaires, rafraîchi en temps réel (postgres_changes).
  Stream<List<TrackComment>> watch(String trackId) {
    final controller = StreamController<List<TrackComment>>();
    late RealtimeChannel channel;
    controller.onListen = () async {
      controller.add(await fetch(trackId));
      channel = supabase.channel('comments-$trackId').onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'comments',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'track_id',
          value: trackId,
        ),
        callback: (_) async {
          if (!controller.isClosed) controller.add(await fetch(trackId));
        },
      ).subscribe();
    };
    controller.onCancel = () {
      supabase.removeChannel(channel);
    };
    return controller.stream;
  }
}
