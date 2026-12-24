// ---------------------------------------------------------------------------
// Chat du groupe : canal 'general' ou 'track:<id>' (par morceau), realtime.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/notifications.dart';

import '../../core/supabase.dart';

class ChatMessage {
  final String id;
  final String channel;
  final String? body;
  final String? trackId;
  final String authorId;
  final String authorName;
  final String createdAt;
  const ChatMessage({
    required this.id,
    required this.channel,
    this.body,
    this.trackId,
    required this.authorId,
    required this.authorName,
    required this.createdAt,
  });
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String,
    channel: j['channel'] as String,
    body: j['body'] as String?,
    trackId: j['track_id'] as String?,
    authorId: j['author_id'] as String? ?? '',
    authorName: (j['author'] as Map?)?['name'] as String? ?? '?',
    createdAt: j['created_at'] as String,
  );
}

class ChatRepository {
  Future<List<ChatMessage>> fetch(String channel) async {
    // Filtre par groupe : sans cela l'app affiche les messages de TOUS les
    // groupes d'un même canal (fuite d'isolation entre tenants) et son
    // comportement diverge du web, qui scope par groupe courant.
    final gid = await currentGroupId();
    final rows = await supabase
        .from('chat_messages')
        .select(
          'id, channel, body, track_id, author_id, created_at, '
          'author:members!chat_messages_author_id_fkey(name)',
        )
        .eq('channel', channel)
        .eq('group_id', gid)
        .order('created_at', ascending: true)
        .limit(500);
    return (rows as List)
        .map((r) => ChatMessage.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Stream<List<ChatMessage>> watch(String channel) {
    final controller = StreamController<List<ChatMessage>>();
    RealtimeChannel? ch;
    controller.onListen = () async {
      controller.add(await fetch(channel));
      ch = supabase
          .channel('chat-$channel')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'channel',
              value: channel,
            ),
            callback: (_) async {
              if (!controller.isClosed) controller.add(await fetch(channel));
            },
          )
          .subscribe();
    };
    controller.onCancel = () { final c = ch; if (c != null) supabase.removeChannel(c); };
    return controller.stream;
  }

  Future<void> send({
    required String channel,
    required String authorId,
    String? body,
    String? trackId,
  }) async {
    await supabase.from('chat_messages').insert(await withGroupId({
      'channel': channel,
      'author_id': authorId,
      'body': body,
      'track_id': trackId,
    }));
    // Notification aux autres membres (respecte leurs préférences).
    try {
      await notify(
        'chat',
        trackId != null ? 'Nouveau message sur un morceau' : 'Nouveau message chat',
        body?.substring(0, body!.length > 140 ? 140 : body.length),
        trackId != null ? '/tracks/$trackId' : '/chat',
        actorId: authorId,
      );
    } catch (_) {}
  }

  /// Marque le canal comme lu pour un membre (badge « non lus »).
  Future<void> markRead(String channel, String memberId) async => supabase
      .from('chat_reads')
      .upsert(await withGroupId({
        'member_id': memberId,
        'channel': channel,
        'last_read_at': DateTime.now().toIso8601String(),
      }), onConflict: 'member_id, channel');
}
