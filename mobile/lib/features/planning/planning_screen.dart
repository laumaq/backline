// Écran /planning : répétitions & concerts (miroir web /planning) — listes
// temps réel, création, export .ics partagé, concert lié à une setlist.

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

class PlanningScreen extends ConsumerStatefulWidget {
  const PlanningScreen({super.key});

  @override
  ConsumerState<PlanningScreen> createState() => _PlanningScreenState();
}

const Map<String, String> _kindLabels = {
  'rehearsal': 'Répète',
  'concert': 'Concert',
  'jam': 'Jam',
  'other': 'Autre',
};

class _PlanningScreenState extends ConsumerState<PlanningScreen> {
  // formulaires
  final _rhTitle = TextEditingController();
  final _rhPlace = TextEditingController();
  final _rhNotes = TextEditingController();
  DateTime? _rhWhen;
  final _evName = TextEditingController();
  final _evPlace = TextEditingController();
  final _evNotes = TextEditingController();
  DateTime? _evWhen;
  String? _evSetlistId;
  String _rhKind = 'rehearsal';
  String _evKind = 'concert';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [
      _rhTitle,
      _rhPlace,
      _rhNotes,
      _evName,
      _evPlace,
      _evNotes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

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

  Future<void> _addRehearsal() async {
    if (_rhWhen == null || _busy) return;
    setState(() => _busy = true);
    await PlanningRepository().addRehearsal(
      title: _rhTitle.text.trim().isEmpty ? null : _rhTitle.text.trim(),
      startsAt: _rhWhen!,
      place: _rhPlace.text.trim().isEmpty ? null : _rhPlace.text.trim(),
      notes: _rhNotes.text.trim().isEmpty ? null : _rhNotes.text.trim(),
      kind: _rhKind,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _rhTitle.clear();
      _rhPlace.clear();
      _rhNotes.clear();
      _rhWhen = null;
      _rhKind = 'rehearsal';
    });
  }

  Future<void> _addEvent() async {
    if (_evName.text.trim().isEmpty || _evWhen == null || _busy) return;
    setState(() => _busy = true);
    await PlanningRepository().addEvent(
      name: _evName.text.trim(),
      startsAt: _evWhen!,
      place: _evPlace.text.trim().isEmpty ? null : _evPlace.text.trim(),
      setlistId: _evSetlistId,
      notes: _evNotes.text.trim().isEmpty ? null : _evNotes.text.trim(),
      kind: _evKind,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _evName.clear();
      _evPlace.clear();
      _evNotes.clear();
      _evWhen = null;
      _evSetlistId = null;
      _evKind = 'concert';
    });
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

  Widget _attendanceRow({
    String? rehearsalId,
    String? eventId,
    required List<Attendee> attendees,
  }) {
    final me = ref.watch(memberProvider).valueOrNull;
    final total = ref.watch(membersListProvider).valueOrNull?.length ?? 0;
    final my = me == null
        ? null
        : attendees
            .where((a) => a.memberId == me.id)
            .map((a) => a.status)
            .firstOrNull;
    final yes = attendees.where((a) => a.status == 'yes').length;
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
            'Présents $yes/$total',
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
                        rehearsalId: rehearsalId,
                        eventId: eventId,
                        status: e.key,
                      ),
              icon: Icon(e.value.$1),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final setlists = ref.watch(setlistsProvider);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('Planning')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '🎵 Répétitions',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _rhTitle,
                    decoration: const InputDecoration(
                      labelText: 'Titre (opt.)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _whenButton(_rhWhen, () async {
                          final w = await _pickWhen(_rhWhen);
                          if (w != null) setState(() => _rhWhen = w);
                        }),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _rhPlace,
                          decoration: const InputDecoration(
                            labelText: 'Lieu',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _rhKind,
                    decoration: const InputDecoration(
                      labelText: 'Type',
                      border: OutlineInputBorder(),
                    ),
                    items: _kindLabels.entries
                        .map((e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _rhKind = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _rhNotes,
                    decoration: const InputDecoration(
                      labelText: 'Notes (morceaux travaillés…)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: _busy || _rhWhen == null
                          ? null
                          : _addRehearsal,
                      child: const Text('Ajouter'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          StreamBuilder<List<Rehearsal>>(
            stream: PlanningRepository().watchRehearsals(),
            builder: (context, snap) {
              final list = (snap.data ?? [])
                  .where(
                    (r) =>
                        DateTime.parse(r.startsAt)
                            .isAfter(now.subtract(const Duration(days: 1))),
                  )
                  .toList();
              if (list.isEmpty) return const SizedBox.shrink();
              return Column(
                children: [
                  for (final r in list)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.music_note),
                      title: Row(
                        children: [
                          Flexible(child: Text(r.title ?? 'Répétition')),
                          const SizedBox(width: 6),
                          Chip(
                            label: Text(
                              _kindLabels[r.kind] ?? r.kind,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_fmtWhen(r.startsAt)}${r.place != null ? ' · 📍 ${r.place}' : ''}${r.notes != null ? ' · ${r.notes}' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          _attendanceRow(
                            rehearsalId: r.id,
                            attendees: r.attendees,
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Exporter .ics',
                            onPressed: () => _shareIcs(
                              uid: r.id,
                              summary: r.title ?? 'Répétition',
                              startsAt: DateTime.parse(r.startsAt),
                              place: r.place,
                              notes: r.notes,
                            ),
                            icon: const Icon(Icons.ios_share, size: 20),
                          ),
                          IconButton(
                            onPressed: () =>
                                PlanningRepository().removeRehearsal(r.id),
                            icon: const Icon(Icons.delete_outline, size: 20),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Text('🎤 Événements', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _evName,
                    decoration: const InputDecoration(
                      labelText: 'Nom',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _evKind,
                    decoration: const InputDecoration(
                      labelText: 'Type',
                      border: OutlineInputBorder(),
                    ),
                    items: _kindLabels.entries
                        .map((e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _evKind = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _whenButton(_evWhen, () async {
                          final w = await _pickWhen(_evWhen);
                          if (w != null) setState(() => _evWhen = w);
                        }),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _evPlace,
                          decoration: const InputDecoration(
                            labelText: 'Lieu',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _evSetlistId,
                    decoration: const InputDecoration(
                      labelText: 'Setlist',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Aucune setlist'),
                      ),
                      for (final s in setlists.valueOrNull ?? [])
                        DropdownMenuItem(value: s.id, child: Text(s.name)),
                    ],
                    onChanged: (v) => setState(() => _evSetlistId = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _evNotes,
                    decoration: const InputDecoration(
                      labelText: 'Notes',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed:
                          _busy ||
                              _evName.text.trim().isEmpty ||
                              _evWhen == null
                          ? null
                          : _addEvent,
                      child: const Text('Ajouter'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          StreamBuilder<List<PlanningEvent>>(
            stream: PlanningRepository().watchEvents(),
            builder: (context, snap) {
              final list = (snap.data ?? [])
                  .where(
                    (e) =>
                        DateTime.parse(e.startsAt)
                            .isAfter(now.subtract(const Duration(days: 1))),
                  )
                  .toList();
              if (list.isEmpty) return const SizedBox.shrink();
              return Column(
                children: [
                  for (final e in list)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.star),
                      title: Row(
                        children: [
                          Flexible(child: Text(e.name)),
                          const SizedBox(width: 6),
                          Chip(
                            label: Text(
                              _kindLabels[e.kind] ?? e.kind,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_fmtWhen(e.startsAt)}${e.place != null ? ' · 📍 ${e.place}' : ''}'
                            '${e.setlistName != null ? ' · setlist ${e.setlistName}' : ''}'
                            '${e.notes != null ? ' · ${e.notes}' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          _attendanceRow(eventId: e.id, attendees: e.attendees),
                        ],
                      ),
                      onTap: e.setlistId != null
                          ? () => context.push('/setlists/${e.setlistId}')
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Exporter .ics',
                            onPressed: () => _shareIcs(
                              uid: e.id,
                              summary: e.name,
                              startsAt: DateTime.parse(e.startsAt),
                              place: e.place,
                              notes: e.notes,
                            ),
                            icon: const Icon(Icons.ios_share, size: 20),
                          ),
                          IconButton(
                            onPressed: () =>
                                PlanningRepository().removeEvent(e.id),
                            icon: const Icon(Icons.delete_outline, size: 20),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
