// ---------------------------------------------------------------------------
// Notifications in-app : boîte de réception (realtime) + préférences
// (mode lourd/moyen/léger + toggle par type). Miroir web /notifications.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/notifications.dart';
import '../../core/supabase.dart';

class NotificationsRepository {
  Future<List<NotifRow>> fetch(String memberId) async {
    final rows = await supabase
        .from('notifications')
        .select('*')
        .eq('member_id', memberId)
        .order('created_at', ascending: false)
        .limit(100);
    return (rows as List)
        .map((r) => NotifRow.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Stream<List<NotifRow>> watch(String memberId) {
    final controller = StreamController<List<NotifRow>>();
    RealtimeChannel? channel;
    controller.onListen = () async {
      controller.add(await fetch(memberId));
      channel = supabase
          .channel('notifications-$memberId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'member_id',
              value: memberId,
            ),
            callback: (_) async {
              if (!controller.isClosed) controller.add(await fetch(memberId));
            },
          )
          .subscribe();
    };
    controller.onCancel = () {
      final c = channel;
      if (c != null) supabase.removeChannel(c);
    };
    return controller.stream;
  }

  Future<int> unreadCount(String memberId) async {
    final rows = await supabase
        .from('notifications')
        .select('id')
        .eq('member_id', memberId)
        .isFilter('read_at', null);
    return (rows as List).length;
  }

  Future<void> markRead(String id) => supabase
      .from('notifications')
      .update({'read_at': DateTime.now().toIso8601String()}).eq('id', id);

  Future<void> markAllRead(String memberId) => supabase
      .from('notifications')
      .update({'read_at': DateTime.now().toIso8601String()})
      .eq('member_id', memberId)
      .isFilter('read_at', null);

  Future<NotifPrefs> fetchPrefs(String memberId) async {
    final rows = await supabase
        .from('notification_prefs')
        .select('*')
        .eq('member_id', memberId)
        .limit(1);
    if (rows.isNotEmpty) {
      return NotifPrefs.fromJson(rows.first as Map<String, dynamic>);
    }
    return NotifPrefs(memberId: memberId);
  }

  Future<void> savePrefs(NotifPrefs prefs) async => supabase
      .from('notification_prefs')
      .upsert(await withGroupId({...prefs.toRow(), 'updated_at': DateTime.now().toIso8601String()}));
}
