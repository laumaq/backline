// Écran /planning : vrai agenda en mode liste — boutons dédiés
// « + Répétition » (récurrence possible), « + Concert », « + Événement » ;
// chaque occurrence : tous les membres présents par défaut, chacun peut
// signaler son absence, présence visible en lecture. Export .ics, realtime.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/widgets/app_drawer.dart';
import '../../l10n/app_localizations.dart';
import '../../core/format.dart';
import '../../core/ics.dart';
import '../../core/polls.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/states.dart';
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

String _kindLabel(BuildContext context, String kind) =>
    AppLocalizations.of(context).planningKind(kind);

const Map<String, IconData> _kindIcons = {
  'rehearsal': Icons.music_note,
  'concert': Icons.star,
  'jam': Icons.celebration,
  'other': Icons.event,
};

Color _kindColor(String kind, BuildContext context) {
  final bl = Theme.of(context).extension<BacklineTheme>()!;
  return switch (kind) {
    'rehearsal' => AppColors.primary,
    'concert' => bl.danger,
    'jam' => AppColors.secondary,
    _ => bl.muted,
  };
}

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
  final List<AvailabilityPoll> polls;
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
    this.polls = const [],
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
  late final Stream<void> _pollChanges = PlanningRepository().watchPollChanges();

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
                    items: ['concert', 'jam', 'other']
                        .map((k) => DropdownMenuItem(
                              value: k,
                              child: Text(_kindLabel(context, k)),
                            ))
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
    final members = ref.watch(membersListProvider).valueOrNull ?? [];
    final total = members.isNotEmpty ? members.length : item.attendees.length;
    // Par défaut tout le monde est présent : seuls "no"/"maybe" comptent absents.
    final byMember = {for (final a in item.attendees) a.memberId: a.status};
    String nameOf(String memberId) =>
        members.where((m) => m.id == memberId).map((m) => m.name).firstOrNull ??
        item.attendees
            .where((a) => a.memberId == memberId)
            .map((a) => a.memberName)
            .firstOrNull ??
        '…';
    final statusOf = (String id) => byMember[id] ?? 'yes';
    final present =
        total - item.attendees.where((a) => a.status != 'yes').length;
    final my = me == null ? 'yes' : statusOf(me.id);
    const icons = {
      'yes': (Icons.check_circle, 'Présent'),
      'maybe': (Icons.help_outline, 'Peut-être'),
      'no': (Icons.cancel_outlined, 'Absent'),
    };
    final statusColor = {
      'yes': Theme.of(context).extension<BacklineTheme>()!.success,
      'maybe': Theme.of(context).extension<BacklineTheme>()!.warning,
      'no': Theme.of(context).extension<BacklineTheme>()!.danger,
    };
    final allIds = members.isNotEmpty
        ? members.map((m) => m.id).toList()
        : item.attendees.map((a) => a.memberId).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Présents $present/$total',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final id in allIds)
              Chip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: Icon(
                  icons[statusOf(id)]?.$1 ?? Icons.check_circle,
                  size: 16,
                  color: statusColor[statusOf(id)],
                ),
                label: Text(nameOf(id), style: const TextStyle(fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Text('Je serai : ', style: TextStyle(fontSize: 12)),
            for (final e in icons.entries)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: OutlinedButton(
                  onPressed: me == null
                      ? null
                      : () async {
                          try {
                            await PlanningRepository().setMyAttendance(
                              memberId: me.id,
                              rehearsalId: item.isEvent ? null : item.id,
                              eventId: item.isEvent ? item.id : null,
                              status: e.key,
                            );
                            // Rafraîchit la liste (le realtime n'est pas actif).
                            if (mounted) setState(() {});
                          } catch (err) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Présence impossible : $err'),
                                ),
                              );
                            }
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    foregroundColor: my == e.key
                        ? Theme.of(context).colorScheme.primary
                        : null,
                    side: my == e.key
                        ? BorderSide(
                            color: Theme.of(context).colorScheme.primary,
                            width: 2,
                          )
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(e.value.$1, size: 20),
                      const SizedBox(width: 6),
                      Text(e.value.$2),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------- sondages
  Future<void> _createPollDialog(_AgendaItem item) async {
    final q = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).planningPollTitle),
        content: TextField(
          controller: q,
          autofocus: true,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).planningAddPoll,
            hintText: AppLocalizations.of(context).planningPollHint,
          ),
          onSubmitted: (_) => Navigator.pop(context, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context).planningCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context).planningCreate),
          ),
        ],
      ),
    );
    if (ok != true || q.text.trim().isEmpty) return;
    final me = ref.read(memberProvider).valueOrNull;
    try {
      await PlanningRepository().createPoll(
        rehearsalId: item.isEvent ? null : item.id,
        eventId: item.isEvent ? item.id : null,
        question: q.text.trim(),
        memberId: me?.id,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sondage impossible : $e')),
        );
      }
    }
  }

  Widget _pollSection(_AgendaItem item) {
    final me = ref.watch(memberProvider).valueOrNull;
    const choiceIcons = {
      'yes': (Icons.check_circle, 'Oui'),
      'maybe': (Icons.help_outline, 'Peut-être'),
      'no': (Icons.cancel_outlined, 'Non'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 20),
        for (final p in item.polls) ...[
          Row(
            children: [
              const Icon(Icons.how_to_vote, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  p.question,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Supprimer le sondage',
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Supprimer ce sondage ?'),
                      content: const Text('Les votes seront perdus.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('Annuler'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Supprimer'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    try {
                      await PlanningRepository().deletePoll(p.id);
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Suppression impossible : $e')),
                        );
                      }
                    }
                  }
                },
                icon: const Icon(Icons.delete_outline, size: 18),
              ),
            ],
          ),
          Builder(
            builder: (context) {
              final t = tallyVotes(p.votes);
              final my = myChoice(p.votes, me?.id);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${t.yes} oui · ${t.maybe} peut-être · ${t.no} non',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (p.votes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final v in p.votes)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            avatar: Icon(
                              choiceIcons[v.choice]?.$1 ?? Icons.check_circle,
                              size: 16,
                            ),
                            label: Text(
                              '${v.memberName} ${v.choice == 'yes' ? '✓' : v.choice == 'maybe' ? '?' : '✗'}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (final e in choiceIcons.entries)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: OutlinedButton(
                            onPressed: me == null
                                ? null
                                : () async {
                                    try {
                                      await PlanningRepository().votePoll(
                                        pollId: p.id,
                                        memberId: me.id,
                                        choice: e.key,
                                      );
                                    } catch (err) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Vote impossible : $err'),
                                          ),
                                        );
                                      }
                                    }
                                  },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              foregroundColor: my == e.key
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                              side: my == e.key
                                  ? BorderSide(
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                      width: 2,
                                    )
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(e.value.$1, size: 18),
                                const SizedBox(width: 4),
                                Text(e.value.$2, style: const TextStyle(fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _createPollDialog(item),
            icon: const Icon(Icons.add, size: 18),
            label: Text(AppLocalizations.of(context).planningAddPoll),
          ),
        ),
      ],
    );
  }

  Future<void> _deleteItem(_AgendaItem item) async {
    final isSeries =
        !item.isEvent && (item.seriesId != null || item.recurrence != null && item.recurrence != 'none');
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
    try {
      if (item.isEvent) {
        await PlanningRepository().removeEvent(item.id);
      } else {
        // « Toute la série » depuis une occurrence : cibler la tête de série.
        final targetId =
            choice == 'series' ? (item.seriesId ?? item.id) : item.id;
        await PlanningRepository().removeRehearsal(
          targetId,
          wholeSeries: choice == 'series',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Suppression impossible : $e')),
        );
      }
      return;
    }
    // Rafraîchit la liste (le realtime n'est pas forcément actif sur la table).
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        leading: const MenuButton(),
        title: Text(AppLocalizations.of(context).planningTitle),
      ),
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
                    label: Text(AppLocalizations.of(context).planningAddRehearsal),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _addEventDialog(defaultKind: 'concert'),
                    icon: const Icon(Icons.star),
                    label: Text(AppLocalizations.of(context).planningAddConcert),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _addEventDialog(defaultKind: 'jam'),
                    icon: const Icon(Icons.event),
                    label: Text(AppLocalizations.of(context).planningAddEvent),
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
                        polls: r.polls,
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
                        polls: e.polls,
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
                  // Les 2 prochaines répètes en avant, le reste en compact.
                  final featured =
                      upcoming.where((i) => !i.isEvent).take(2).toList();
                  final rest =
                      upcoming.where((i) => !featured.contains(i)).toList();
                  // Rebuild aussi quand un sondage/vote change (realtime).
                  return StreamBuilder<void>(
                    stream: _pollChanges,
                    builder: (context, _) => ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      if (upcoming.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(AppLocalizations.of(context).planningNone),
                        ),
                      if (featured.isNotEmpty) ...[
                        const SectionHeader(label: 'PROCHAINES RÉPÈTES'),
                        for (final i in featured) _featuredTile(i),
                      ],
                      if (rest.isNotEmpty) ...[
                        const SectionHeader(label: 'À VENIR'),
                        for (final i in rest) _compactTile(i),
                      ],
                      if (past.isNotEmpty)
                        ListTile(
                          dense: true,
                          title: Text('Voir les ${past.length} date(s) passée(s)'),
                          trailing: const Icon(Icons.history),
                          onTap: () => context.push('/planning/past'),
                        ),
                    ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// En-tête commun d'une tuile : badge date + titre + libellé de type +
  /// icône série, en Wrap (plus d'overflow de pixels).
  Widget _tileHeader(_AgendaItem i, DateTime d, Color kindColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DateBadge(date: d, color: kindColor),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(_kindIcons[i.kind] ?? Icons.event, size: 16, color: kindColor),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  i.title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Chip(
                label: Text(
                  _kindLabel(context, i.kind),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              if (!i.isEvent && i.recurrence != null && i.recurrence != 'none')
                Icon(Icons.repeat, size: 16, color: kindColor),
            ],
          ),
        ),
        _tileActions(i, d),
      ],
    );
  }

  Widget _tileActions(_AgendaItem i, DateTime d) => Row(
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
            tooltip: 'Supprimer',
            onPressed: () => _deleteItem(i),
            icon: const Icon(Icons.delete_outline, size: 20),
          ),
        ],
      );

  String _whenLine(_AgendaItem i) =>
      '${_fmtWhen(i.startsAt)}'
      '${i.place != null ? ' · ${i.place}' : ''}'
      '${i.setlistName != null ? ' · setlist ${i.setlistName}' : ''}';

  /// Tuile mise en avant (2 prochaines répètes) : date, lieu, plan de bataille
  /// (notes + setlist) et présence détaillée avec les noms.
  Widget _featuredTile(_AgendaItem i) {
    final d = DateTime.parse(i.startsAt);
    final kindColor = _kindColor(i.kind, context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tileHeader(i, d, kindColor),
            const SizedBox(height: 8),
            Text(_whenLine(i), style: Theme.of(context).textTheme.bodyMedium),
            if (i.notes != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.route, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        i.notes!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (i.setlistId != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => context.push('/setlists/${i.setlistId}'),
                icon: const Icon(Icons.playlist_play, size: 18),
                label: Text('Setlist « ${i.setlistName ?? ''} »'),
              ),
            ],
            const Divider(height: 20),
            _attendanceRow(i),
            _pollSection(i),
          ],
        ),
      ),
    );
  }

  /// Tuile compacte dépliable pour les autres dates à venir.
  Widget _compactTile(_AgendaItem i) {
    final d = DateTime.parse(i.startsAt);
    final kindColor = _kindColor(i.kind, context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        title: _tileHeader(i, d, kindColor),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(_whenLine(i), style: Theme.of(context).textTheme.bodySmall),
          ),
          if (i.notes != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(i.notes!, style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
          if (i.setlistId != null) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => context.push('/setlists/${i.setlistId}'),
              icon: const Icon(Icons.playlist_play, size: 18),
              label: Text('Setlist « ${i.setlistName ?? ''} »'),
            ),
          ],
          const Divider(height: 16),
          _attendanceRow(i),
          _pollSection(i),
        ],
      ),
    );
  }
}

/// Écran /planning/past : dates passées, en lecture seule, en liste compacte.
class PastPlanningScreen extends StatelessWidget {
  const PastPlanningScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Dates passées')),
      body: StreamBuilder<List<Rehearsal>>(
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
                (a, b) => DateTime.parse(b.startsAt).compareTo(DateTime.parse(a.startsAt)),
              );
            final past = items
                .where((i) => !DateTime.parse(i.startsAt)
                    .isAfter(now.subtract(const Duration(days: 1))))
                .toList();
            if (past.isEmpty) {
              return const Center(child: Text('Aucune date passée.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: past.length,
              itemBuilder: (context, idx) {
                final i = past[idx];
                final d = DateTime.parse(i.startsAt);
                final color = _kindColor(i.kind, context);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: DateBadge(date: d, color: color),
                    title: Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(_kindIcons[i.kind] ?? Icons.event, size: 16, color: color),
                        Text(i.title),
                        Chip(
                          label: Text(
                            _kindLabel(context, i.kind),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ],
                    ),
                    subtitle: Text(
                      '${_fmtWhen(i.startsAt)}${i.place != null ? ' · ${i.place}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
