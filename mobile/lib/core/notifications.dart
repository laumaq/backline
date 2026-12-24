// ---------------------------------------------------------------------------
// Logique pure des notifications : filtrage selon les préférences (mode +
// types) et fan-out vers les membres concernés. Testée.
// ---------------------------------------------------------------------------

import 'package:supabase_flutter/supabase_flutter.dart';

import 'group_scope.dart';
import 'supabase.dart';

typedef NotifType = String; // 'comment' | 'task' | 'event' | 'poll' | 'chat'

const notifTypeLabels = {
  'comment': 'Commentaires',
  'task': 'Tâches',
  'event': 'Agenda (répètes/concerts)',
  'poll': 'Sondages de dispo',
  'chat': 'Chat',
};

const notifModeLabels = {
  'immediate': 'Lourd — immédiat (push/email)',
  'hourly': 'Moyen — récap horaire',
  'daily': 'Léger — récap quotidien',
};

class NotifPrefs {
  final String memberId;
  final String mode;
  final bool onComment;
  final bool onTask;
  final bool onEvent;
  final bool onPoll;
  final bool onChat;
  const NotifPrefs({
    required this.memberId,
    this.mode = 'immediate',
    this.onComment = true,
    this.onTask = true,
    this.onEvent = true,
    this.onPoll = true,
    this.onChat = true,
  });
  bool enabledFor(String type) => switch (type) {
    'comment' => onComment,
    'task' => onTask,
    'event' => onEvent,
    'poll' => onPoll,
    'chat' => onChat,
    _ => true,
  };
  Map<String, dynamic> toRow() => {
    'member_id': memberId,
    'mode': mode,
    'on_comment': onComment,
    'on_task': onTask,
    'on_event': onEvent,
    'on_poll': onPoll,
    'on_chat': onChat,
  };
  factory NotifPrefs.fromJson(Map<String, dynamic> j) => NotifPrefs(
    memberId: j['member_id'] as String,
    mode: (j['mode'] as String?) ?? 'immediate',
    onComment: (j['on_comment'] as bool?) ?? true,
    onTask: (j['on_task'] as bool?) ?? true,
    onEvent: (j['on_event'] as bool?) ?? true,
    onPoll: (j['on_poll'] as bool?) ?? true,
    onChat: (j['on_chat'] as bool?) ?? true,
  );
}

class NotifRow {
  final String id;
  final String memberId;
  final String type;
  final String title;
  final String? body;
  final String? link;
  final String? actorId;
  final String? readAt;
  final String createdAt;
  const NotifRow({
    required this.id,
    required this.memberId,
    required this.type,
    required this.title,
    this.body,
    this.link,
    this.actorId,
    this.readAt,
    required this.createdAt,
  });
  bool get isRead => readAt != null;
  factory NotifRow.fromJson(Map<String, dynamic> j) => NotifRow(
    id: j['id'] as String,
    memberId: j['member_id'] as String,
    type: j['type'] as String,
    title: j['title'] as String,
    body: j['body'] as String?,
    link: j['link'] as String?,
    actorId: j['actor_id'] as String?,
    readAt: j['read_at'] as String?,
    createdAt: j['created_at'] as String,
  );
}

/// Un membre veut-il recevoir ce type ? Sans prefs : oui (défaut).
bool shouldNotify(NotifPrefs? prefs, String type) =>
    prefs?.enabledFor(type) ?? true;

/// Lignes à insérer : l'auteur exclu, les types désactivés exclus.
List<Map<String, dynamic>> buildNotifications({
  required List<({String id, NotifPrefs? prefs})> members,
  required String type,
  String? actorId,
  required Map<String, dynamic> Function() make,
}) {
  final rows = <Map<String, dynamic>>[];
  for (final m in members) {
    if (actorId != null && m.id == actorId) continue;
    if (!shouldNotify(m.prefs, type)) continue;
    rows.add({...make(), 'member_id': m.id, 'type': type, 'actor_id': actorId});
  }
  return rows;
}

/// Membre courant (via members.user_id = auth.uid()), ou null.
Future<String?> currentMemberId() async {
  final user = supabase.auth.currentUser;
  if (user == null) return null;
  final rows = await supabase
      .from('members')
      .select('id')
      .eq('user_id', user.id)
      .limit(1);
  if (rows.isEmpty) return null;
  return (rows.first as Map<String, dynamic>)['id'] as String;
}

/// Fan-out réel : membres + prefs, puis insert. [only] restreint les
/// destinataires (ex. assigné d'une tâche) ; sinon tous les membres.
Future<void> notify(
  String type,
  String title,
  String? body,
  String? link, {
  List<String>? only,
  String? actorId,
}) async {
  final members = await supabase
      .from('members')
      .select('id')
      .eq('group_id', await currentGroupId());
  final ids = (members as List).map((m) => m['id'] as String).toList();
  final wanted = only ?? ids;
  if (wanted.isEmpty) return;
  final prefsRows = await supabase
      .from('notification_prefs')
      .select('member_id, on_comment, on_task, on_event, on_poll, on_chat')
      .inFilter('member_id', wanted);
  final prefsByMember = {
    for (final p in (prefsRows as List))
      p['member_id'] as String: NotifPrefs.fromJson(p as Map<String, dynamic>),
  };
  final rows = buildNotifications(
    members: wanted
        .map((id) => (id: id, prefs: prefsByMember[id]))
        .toList(),
    type: type,
    actorId: actorId,
    make: () => {'title': title, 'body': body, 'link': link},
  );
  if (rows.isNotEmpty) {
    await supabase.from('notifications').insert(await withGroupIdAll(rows));
  }
}
