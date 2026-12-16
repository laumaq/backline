// Écran /planning : vrai agenda en mode liste — boutons dédiés
// « + Répétition » (récurrence possible), « + Concert », « + Événement » ;
// chaque occurrence : tous les membres présents par défaut, chacun peut
// signaler son absence, présence visible en lecture. Export .ics, realtime.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/ics.dart';
import '../auth/auth_providers.dart';
import '../setlists/setlists_screen.dart';
import 'planning_repository.dart';

String _fmtWhen(String iso) {
  final d = DateTime.parse(iso).toLocal();
  String p(int n) => n.toString().padLeft(2, '0');
  const days = ['lun', 'mar', 'mer', 'jeu', 'ven', 'sam', 'dim'];
  return '${days[d.weekday - 1]} ${p(d.day)}/${p(d.month)}/${d.year} '
      '${p(d.hour)}:${p(d.minute)}';
}

Future<void> _shareIcs({
  required String uid,
  required String summary,
  required DateTime startsAt,
  String? place,
  String? notes,
}) async {
  final ics = buildIcs(
    uid: uid,
    summary: summary,
    startsAt: startsAt,
    durationMinutes: 180,
    place: place,
    description: notes,
  );
  final dir = await getTemporaryDirectory();
  final file = File(
    '${dir.path}/$summary.ics'.replaceAll(RegExp(r'[^\w.-]'), '-'),
  );
  await file.writeAsString(ics);
  await Share.shareXFiles([XFile(file.path)], text: summary);
}

const Map<String, String> _kindLabels = {
  'rehearsal': 'Répète',
  'concert': 'Concert',
  'jam': 'Jam',
  'other': 'Autre',
};

const Map<String, IconData> _kindIcons = {
  'rehearsal': Icons.music_note,
  'concert': Icons.star,
  'jam': Icons.celebration,
  'other': Icons.event,
};

/// Élément d'agenda unifié (répétition ou événement).
class _AgendaItem {
  final String id;
  final String kind;
  final String title;
  final String startsAt;
  final String? place;
  final String? notes;
  final String? setlistId;
  final String? setlistName;
  final String? seriesId;
  final String? recurrence;
  final List<Attendee> attendees;
  final bool isEvent;
  const _AgendaItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.startsAt,
    this.place,
    this.notes,
    this.setlistId,
    this.setlistName,
    this.seriesId,
    this.recurrence,
    this.attendees = const [],
    required this.isEvent,
  });
}

class PlanningScreen extends ConsumerStatefulWidget {
  const PlanningScreen({super.key});

  @override
  ConsumerState<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends ConsumerState<PlanningScreen> {
  bool _busy = false;
  bool _showPast = false;

  Future<DateTime?> _pickWhen(DateTime? initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null) return null;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial ?? DateTime.now()),
    );
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Widget _whenButton(DateTime? when, VoidCallback onTap) => OutlinedButton.icon(
    onPressed: onTap,
    icon: const Icon(Icons.schedule),
    label: Text(
      when == null
          ? 'Date & heure'
          : '${frDate(when.toIso8601String().substring(0, 10))} '
                '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
    ),
  );

  // ------------------------------------------------------------- dialogues
  Future<void> _addRehearsalDialog() async {
    final title = TextEditingController();
    final place = TextEditingController();
    final notes = TextEditingController();
    DateTime? when;
    String recurrence = 'none';
    String endMode = 'count'; // 'count' | 'until' | 'forever'
    final countC = TextEditingController(text: '8');
    DateTime? until;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          title: const Text('＋ Répétition'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Titre (opt.)'),
                ),
                const SizedBox(height: 8),
                _whenButton(when, () async {
                  final w = await _pickWhen(when);
                  if (w != null) setD(() => when = w);
                }),
                const SizedBox(height: 8),
                TextField(
                  controller: place,
                  decoration: const InputDecoration(labelText: 'Lieu'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(labelText: 'Notes (opt.)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: recurrence,
                  decoration: const InputDecoration(labelText: 'Récurrence'),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('Aucune')),
                    DropdownMenuItem(value: 'daily', child: Text('Quotidienne')),
                    DropdownMenuItem(value: 'weekly', child: Text('Hebdomadaire')),
                    DropdownMenuItem(value: 'monthly', child: Text('Mensuelle')),
                  ],
                  onChanged: (v) {
                    if (v != null) setD(() => recurrence = v);
                  },
                ),
                if (recurrence != 'none') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: endMode,
                    decoration: const InputDecoration(labelText: 'Jusqu\'à'),
                    items: const [
                      DropdownMenuItem(value: 'count', child: Text('Nombre d\'occurrences')),
                      DropdownMenuItem(value: 'until', child: Text('Une date')),
                      DropdownMenuItem(value: 'forever', child: Text('Sans fin (52 sem.)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setD(() => endMode = v);
                    },
                  ),
                  if (endMode == 'count') ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: countC,
                      decoration: const InputDecoration(labelText: 'Occurrences (total)'),
                      keyboardType: TextInputType.number,
                    ),
                  ],
                  if (endMode == 'until') ...[
                    const SizedBox(height: 8),
                    _whenButton(until, () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: until ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setD(() => until = d);
                    }),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () async {
                if (when == null) return;
                Navigator.pop(context);
                setState(() => _busy = true);
                await PlanningRepository().addRehearsal(
                  title: title.text.trim().isEmpty ? null : title.text.trim(),
                  startsAt: when!,
                  place: place.text.trim().isEmpty ? null : place.text.trim(),
                  notes: notes.text.trim().isEmpty ? null : notes.text.trim(),
                  recurrence: recurrence,
                  recurrenceUntil: endMode == 'until' ? until : null,
                  recurrenceCount: endMode == 'count'
                      ? int.tryParse(countC.text)
                      : null,
                );
                if (mounted) setState(() => _busy = false);
              },
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addEventDialog({required String defaultKind}) async {
    final name = TextEditingController();
    final place = TextEditingController();
    final notes = TextEditingController();
    DateTime? when;
    String? setlistId;
    String kind = defaultKind;
    final setlists = ref.read(setlistsProvider).valueOrNull ?? [];
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          title: Text(defaultKind == 'concert' ? '＋ Concert' : '＋ Événement'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nom'),
                  autofocus: true,
                ),
                const SizedBox(height: 8),
                _whenButton(when, () async {
                  final w = await _pickWhen(when);
                  if (w != null) setD(() => when = w);
                }),
                const SizedBox(height: 8),
                TextField(
                  controller: place,
                  decoration: const InputDecoration(labelText: 'Lieu'),
                ),
                if (defaultKind != 'concert') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: _kindLabels.entries
                        .where((e) => e.key != 'rehearsal')
                        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setD(() => kind = v);
                    },
                  ),
                ],
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: setlistId,
                  decoration: const InputDecoration(labelText: 'Setlist (opt.)'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Aucune')),
                    for (final s in setlists)
                      DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ],
                  onChanged: (v) => setD(() => setlistId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(labelText: 'Notes (opt.)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () async {
                if (when == null || name.text.trim().isEmpty) return;
                Navigator.pop(context);
                setState(() => _busy = true);
                await PlanningRepository().addEvent(
                  name: name.text.trim(),
                  startsAt: when!,
                  place: place.text.trim().isEmpty ? null : place.text.trim(),
                  setlistId: setlistId,
                  notes: notes.text.trim().isEmpty ? null : notes.text.trim(),
                  kind: kind,
                );
                if (mounted) setState(() => _busy = false);
              },
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- présence
  Widget _attendanceRow(_AgendaItem item) {
    final me = ref.watch(memberProvider).valueOrNull;
    final total = ref.watch(membersListProvider).valueOrNull?.length ?? 0;
    // Par défaut tout le monde est présent : seuls "no"/"maybe" comptent absent.
    final absent = item.attendees
        .where((a) => a.status == 'no' || a.status == 'maybe')
        .length;
    final present = total - absent;
    final my = me == null
        ? 'yes'
        : item.attendees
              .where((a) => a.memberId == me.id)
              .map((a) => a.status)
              .firstOrNull ?? 'yes';
    final icons = {
      'yes': (Icons.check_circle, 'Présent'),
      'maybe': (Icons.help_outline, 'Peut-être'),
      'no': (Icons.cancel_outlined, 'Absent'),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Text(
            'Présents $present/$total',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Spacer(),
          for (final e in icons.entries)
            IconButton(
              tooltip: e.value.$2,
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              color: my == e.key ? Theme.of(context).colorScheme.primary : null,
              onPressed: me == null
                  ? null
                  : () => PlanningRepository().setMyAttendance(
                        memberId: me.id,
                        rehearsalId: item.isEvent ? null : item.id,
                        eventId: item.isEvent ? item.id : null,
                        status: e.key,
                      ),
              icon: Icon(e.value.$1),
            ),
        ],
      ),
    );
  }

  Future<void> _deleteItem(_AgendaItem item) async {
    final isSeries =
        !item.isEvent && (item.seriesId != null || item.recurrence != null && item.recurrence != 'none');
    final choices = <String>[
      'occurrence',
      if (isSeries) 'series',
      'cancel',
    ];
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Supprimer ?'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'occurrence'),
            child: const Text('Cette occurrence seule'),
          ),
          if (isSeries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'series'),
              child: const Text('Toute la série'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'cancel'),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
    if (choice == null || choice == 'cancel') return;
    if (item.isEvent) {
      await PlanningRepository().removeEvent(item.id);
    } else {
      await PlanningRepository().removeRehearsal(
        item.id,
        wholeSeries: choice == 'series',
      );
    }
  }

  // ------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Agenda')),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _addRehearsalDialog,
                    icon: const Icon(Icons.repeat),
                    label: const Text('Répétition'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _addEventDialog(defaultKind: 'concert'),
                    icon: const Icon(Icons.star),
                    label: const Text('Concert'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _addEventDialog(defaultKind: 'jam'),
                    icon: const Icon(Icons.event),
                    label: const Text('Événement'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Rehearsal>>(
              stream: PlanningRepository().watchRehearsals(),
              builder: (context, rSnap) => StreamBuilder<List<PlanningEvent>>(
                stream: PlanningRepository().watchEvents(),
                builder: (context, eSnap) {
                  final items = <_AgendaItem>[
                    for (final r in rSnap.data ?? [])
                      _AgendaItem(
                        id: r.id,
                        kind: r.kind,
                        title: r.title ?? 'Répétition',
                        startsAt: r.startsAt,
                        place: r.place,
                        notes: r.notes,
                        seriesId: r.seriesId,
                        recurrence: r.recurrence,
                        attendees: r.attendees,
                        isEvent: false,
                      ),
                    for (final e in eSnap.data ?? [])
                      _AgendaItem(
                        id: e.id,
                        kind: e.kind,
                        title: e.name,
                        startsAt: e.startsAt,
                        place: e.place,
                        notes: e.notes,
                        setlistId: e.setlistId,
                        setlistName: e.setlistName,
                        attendees: e.attendees,
                        isEvent: true,
                      ),
                  ]..sort(
                      (a, b) => DateTime.parse(a.startsAt).compareTo(DateTime.parse(b.startsAt)),
                    );
                  final upcoming = items
                      .where((i) => DateTime.parse(i.startsAt)
                          .isAfter(now.subtract(const Duration(days: 1))))
                      .toList();
                  final past = items.where((i) => !upcoming.contains(i)).toList();
                  return ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      if (upcoming.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Aucune date à venir.'),
                        ),
                      for (final i in upcoming) _itemTile(i),
                      if (past.isNotEmpty)
                        ListTile(
                          dense: true,
                          title: Text(
                            _showPast
                                ? 'Masquer les ${past.length} date(s) passée(s)'
                                : 'Voir les ${past.length} date(s) passée(s)',
                          ),
                          trailing: Icon(
                            _showPast ? Icons.expand_less : Icons.expand_more,
                          ),
                          onTap: () => setState(() => _showPast = !_showPast),
                        ),
                      if (_showPast) for (final i in past.reversed) _itemTile(i),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemTile(_AgendaItem i) {
    final d = DateTime.parse(i.startsAt);
    return Card(
      child: ListTile(
        leading: Icon(_kindIcons[i.kind] ?? Icons.event),
        title: Row(
          children: [
            Flexible(child: Text(i.title, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 6),
            Chip(
              label: Text(
                _kindLabels[i.kind] ?? i.kind,
                style: Theme.of(context).textTheme.labelSmall,
              ),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            if (!i.isEvent && i.recurrence != null && i.recurrence != 'none')
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.repeat, size: 16),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_fmtWhen(i.startsAt)}'
              '${i.place != null ? ' · 📍 ${i.place}' : ''}'
              '${i.setlistName != null ? ' · setlist ${i.setlistName}' : ''}'
              '${i.notes != null ? ' · ${i.notes}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            _attendanceRow(i),
          ],
        ),
        isThreeLine: true,
        onTap: i.setlistId != null ? () => context.push('/setlists/${i.setlistId}') : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Exporter .ics',
              onPressed: () => _shareIcs(
                uid: i.id,
                summary: i.title,
                startsAt: d,
                place: i.place,
                notes: i.notes,
              ),
              icon: const Icon(Icons.ios_share, size: 20),
            ),
            IconButton(
              onPressed: () => _deleteItem(i),
              icon: const Icon(Icons.delete_outline, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
