// Écran /notifications : préférences (3 modes + types) et boîte de réception
// in-app, realtime, marquer lu / tout lu. Miroir web /notifications.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/notifications.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_providers.dart';
import 'notifications_repository.dart';

String _fmtWhen(String iso) {
  final d = DateTime.parse(iso).toLocal();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
}

const Map<String, IconData> _typeIcons = {
  'comment': Icons.comment_outlined,
  'task': Icons.task_alt,
  'event': Icons.event,
  'poll': Icons.how_to_vote,
  'chat': Icons.forum_outlined,
};

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  NotifPrefs? _prefs;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final me = ref.read(memberProvider).valueOrNull;
    if (me != null) {
      NotificationsRepository().fetchPrefs(me.id).then((p) {
        if (mounted) setState(() => _prefs = p);
      });
    }
  }

  Future<void> _savePrefs(NotifPrefs next) async {
    setState(() {
      _prefs = next;
      _saving = true;
    });
    await NotificationsRepository().savePrefs(next);
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(memberProvider).valueOrNull;
    final repo = NotificationsRepository();
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.notifTitle)),
      body: me == null
          ? Center(child: Text(l.notifLogin))
          : StreamBuilder<List<NotifRow>>(
              stream: repo.watch(me.id),
              builder: (context, snap) {
                final items = snap.data ?? [];
                final unread = items.where((n) => !n.isRead).length;
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_prefs != null) _prefsCard(_prefs!),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          l.notifInbox,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 8),
                          Chip(
                            label: Text(l.notifUnread(unread)),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ],
                        const Spacer(),
                        if (unread > 0)
                          TextButton(
                            onPressed: () => repo.markAllRead(me.id),
                            child: Text(l.notifMarkAll),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(l.notifEmpty),
                      ),
                    for (final n in items)
                      Card(
                        color: n.isRead ? null : Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.25),
                        child: ListTile(
                          leading: Icon(_typeIcons[n.type] ?? Icons.notifications_outlined),
                          title: Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.normal : FontWeight.w600)),
                          subtitle: Text(
                            '${n.body != null ? '${n.body} · ' : ''}${_fmtWhen(n.createdAt)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: n.isRead
                              ? null
                              : IconButton(
                                  tooltip: l.notifMarkRead,
                                  icon: const Icon(Icons.check),
                                  onPressed: () => repo.markRead(n.id),
                                ),
                          onTap: n.link != null
                              ? () => context.push(n.link!)
                              : (n.isRead ? null : () => repo.markRead(n.id)),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }

  Widget _prefsCard(NotifPrefs prefs) {
    final l = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(l.notifPrefs, style: Theme.of(context).textTheme.titleMedium),
                if (_saving) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: prefs.mode,
              decoration: InputDecoration(
                labelText: l.notifMode,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: ['immediate', 'hourly', 'daily']
                  .map((m) => DropdownMenuItem(value: m, child: Text(l.notifModeLabel(m))))
                  .toList(),
              onChanged: (v) {
                if (v != null) _savePrefs(NotifPrefs(memberId: prefs.memberId, mode: v, onComment: prefs.onComment, onTask: prefs.onTask, onEvent: prefs.onEvent, onPoll: prefs.onPoll, onChat: prefs.onChat));
              },
            ),
            const SizedBox(height: 8),
            for (final e in ['comment', 'task', 'event', 'poll', 'chat'])
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(l.notifTypeLabel(e), style: const TextStyle(fontSize: 14)),
                value: prefs.enabledFor(e),
                onChanged: (v) {
                  final p = NotifPrefs(memberId: prefs.memberId, mode: prefs.mode, onComment: prefs.onComment, onTask: prefs.onTask, onEvent: prefs.onEvent, onPoll: prefs.onPoll, onChat: prefs.onChat);
                  switch (e) {
                    case 'comment': _savePrefs(NotifPrefs(memberId: p.memberId, mode: p.mode, onComment: v, onTask: p.onTask, onEvent: p.onEvent, onPoll: p.onPoll, onChat: p.onChat));
                    case 'task': _savePrefs(NotifPrefs(memberId: p.memberId, mode: p.mode, onComment: p.onComment, onTask: v, onEvent: p.onEvent, onPoll: p.onPoll, onChat: p.onChat));
                    case 'event': _savePrefs(NotifPrefs(memberId: p.memberId, mode: p.mode, onComment: p.onComment, onTask: p.onTask, onEvent: v, onPoll: p.onPoll, onChat: p.onChat));
                    case 'poll': _savePrefs(NotifPrefs(memberId: p.memberId, mode: p.mode, onComment: p.onComment, onTask: p.onTask, onEvent: p.onEvent, onPoll: v, onChat: p.onChat));
                    case 'chat': _savePrefs(NotifPrefs(memberId: p.memberId, mode: p.mode, onComment: p.onComment, onTask: p.onTask, onEvent: p.onEvent, onPoll: p.onPoll, onChat: v));
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}
