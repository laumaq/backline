// Écran /setlists/:id : détail d'une setlist — morceaux réordonnables
// (ReorderableListView), ajout, notes, tonalité/capo, durée totale.

import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/local_cache.dart';
import '../../core/player_service.dart';
import '../../core/theme/app_colors.dart';
import '../tracks/tracks_list_screen.dart';
import 'setlists_repository.dart';
import 'setlists_screen.dart';

final setlistItemsProvider = FutureProvider.family<List<SetlistItem>, String>(
  (ref, setlistId) => SetlistsRepository().fetchItems(setlistId),
);

class SetlistDetailScreen extends ConsumerStatefulWidget {
  final String setlistId;
  const SetlistDetailScreen({super.key, required this.setlistId});

  @override
  ConsumerState<SetlistDetailScreen> createState() =>
      _SetlistDetailScreenState();
}

class _SetlistDetailScreenState extends ConsumerState<SetlistDetailScreen> {
  final _notesDraft = <String, TextEditingController>{};
  final _keyDraft = <String, TextEditingController>{};
  final _capoDraft = <String, TextEditingController>{};
  String? _addTrackId;

  TextEditingController _keyOf(SetlistItem it) => _keyDraft.putIfAbsent(
    it.id,
    () => TextEditingController(text: it.keySignature ?? ''),
  );

  TextEditingController _capoOf(SetlistItem it) => _capoDraft.putIfAbsent(
    it.id,
    () => TextEditingController(text: it.capo != null ? '${it.capo}' : ''),
  );

  TextEditingController _notesOf(SetlistItem it) => _notesDraft.putIfAbsent(
    it.id,
    () => TextEditingController(text: it.notes ?? ''),
  );

  @override
  void dispose() {
    for (final c in [
      ..._notesDraft.values,
      ..._keyDraft.values,
      ..._capoDraft.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    if (_addTrackId == null) return;
    final repo = SetlistsRepository();
    final current =
        ref.read(setlistItemsProvider(widget.setlistId)).valueOrNull ?? [];
    await repo.addItem(widget.setlistId, _addTrackId!, current.length);
    setState(() => _addTrackId = null);
    ref.invalidate(setlistItemsProvider(widget.setlistId));
  }

  Future<void> _remove(SetlistItem it, List<SetlistItem> items) async {
    await SetlistsRepository().removeItem(it.id);
    final remaining = items.where((x) => x.id != it.id).toList();
    for (var i = 0; i < remaining.length; i++) {
      remaining[i] = SetlistItem(
        id: remaining[i].id,
        setlistId: remaining[i].setlistId,
        trackId: remaining[i].trackId,
        position: i,
        notes: remaining[i].notes,
        keySignature: remaining[i].keySignature,
        capo: remaining[i].capo,
        track: remaining[i].track,
      );
    }
    await SetlistsRepository().persistOrder(remaining);
    ref.invalidate(setlistItemsProvider(widget.setlistId));
  }

  Future<void> _reorder(
    int oldIndex,
    int newIndex,
    List<SetlistItem> items,
  ) async {
    if (newIndex > oldIndex) newIndex -= 1;
    final next = [...items];
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);
    final reordered = [
      for (var i = 0; i < next.length; i++)
        SetlistItem(
          id: next[i].id,
          setlistId: next[i].setlistId,
          trackId: next[i].trackId,
          position: i,
          notes: next[i].notes,
          keySignature: next[i].keySignature,
          capo: next[i].capo,
          track: next[i].track,
        ),
    ];
    await SetlistsRepository().persistOrder(reordered);
    ref.invalidate(setlistItemsProvider(widget.setlistId));
  }

  /// Lance la setlist comme une playlist : dernière version de chaque
  /// morceau, dans l'ordre de la setlist.
  Future<void> _playSetlist(List<SetlistItem> list) async {
    final tracks = ref.read(tracksProvider).valueOrNull ?? [];
    final entries = <QueueEntry>[];
    for (final it in list) {
      final versions = tracks
          .where((t) => t.title == it.track?.title)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      final t = versions.isNotEmpty ? versions.first : it.track;
      if (t == null) continue;
      entries.add(
        QueueEntry(
          trackId: t.id,
          title: t.title,
          resolveUrl: () => resolvePlayable(t.fileUrl),
        ),
      );
    }
    if (entries.isEmpty) return;
    await PlayerService.instance.playQueue(entries);
    if (mounted) context.push('/now-playing');
  }

  Future<void> _exportTxt(Setlist? setlist, List<SetlistItem> list) async {
    if (setlist == null) return;
    final total = list.fold<double>(
      0,
      (acc, it) => acc + (it.track?.duration ?? 0),
    );
    final lines = <String>[
      'Setlist : ${setlist.name}',
      'Durée totale : ${fmtDuration(total)}',
      '',
      for (var i = 0; i < list.length; i++)
        '${i + 1}. ${list[i].track?.title ?? '?'}${list[i].track?.duration != null ? ' (${fmtDuration(list[i].track!.duration!)})' : ''}'
            '${list[i].keySignature != null ? ' [${list[i].keySignature}]' : ''}'
            '${list[i].capo != null ? ' (capo ${list[i].capo})' : ''}'
            '${list[i].notes != null ? ' — ${list[i].notes}' : ''}',
    ];
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/${setlist.name.replaceAll(RegExp(r'[^\\w-]+'), '-')}.txt',
    );
    await file.writeAsString(lines.join('\n'));
    await Share.shareXFiles([
      XFile(file.path),
    ], text: 'Setlist ${setlist.name}');
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(setlistItemsProvider(widget.setlistId));
    final tracks = ref.watch(tracksProvider);
    final setlists = ref.watch(setlistsProvider);
    final setlist = setlists.valueOrNull
        ?.where((s) => s.id == widget.setlistId)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(setlist?.name ?? 'Setlist'),
        actions: [
          IconButton(
            tooltip: 'Lire la setlist (dernières versions)',
            onPressed: () =>
                items.whenOrNull(data: (list) => _playSetlist(list)),
            icon: const Icon(Icons.play_circle_fill),
            color: AppColors.primary,
          ),
          IconButton(
            tooltip: 'Exporter / partager (.txt)',
            onPressed: () =>
                items.whenOrNull(data: (list) => _exportTxt(setlist, list)),
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (list) {
          final total = list.fold<double>(
            0,
            (acc, it) => acc + (it.track?.duration ?? 0),
          );
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Text(
                      '${list.length} morceau${list.length > 1 ? 'x' : ''} · ${fmtDuration(total)}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const Spacer(),
                    DropdownButton<String>(
                      value: _addTrackId,
                      hint: const Text('+ Ajouter'),
                      items: [
                        for (final t in (tracks.valueOrNull ?? []).where(
                          (t) => !list.any((i) => i.trackId == t.id),
                        ))
                          DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              t.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() => _addTrackId = v);
                        if (v != null) _add();
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Center(
                        child: Text('Setlist vide — ajoute un morceau.'),
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: list.length,
                        onReorder: (o, n) => _reorder(o, n, list),
                        itemBuilder: (context, i) {
                          final it = list[i];
                          return Dismissible(
                            key: ValueKey(it.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: Theme.of(context).extension<BacklineTheme>()!
                                  .danger
                                  .withValues(alpha: 0.85),
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              child: const Icon(
                                Icons.delete,
                                color: Colors.white,
                              ),
                            ),
                            onDismissed: (_) => _remove(it, list),
                            child: Card(
                              child: ListTile(
                                key: ValueKey('tile-${it.id}'),
                                leading: CircleAvatar(child: Text('${i + 1}')),
                                title: InkWell(
                                  onTap: () =>
                                      context.push('/tracks/${it.trackId}'),
                                  child: Text(it.track?.title ?? '?'),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (it.track?.duration != null)
                                      Text(fmtDuration(it.track!.duration!)),
                                    TextField(
                                      controller: _notesOf(it),
                                      decoration: const InputDecoration(
                                        hintText: 'Note de transition…',
                                        isDense: true,
                                        border: InputBorder.none,
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                      onSubmitted: (v) =>
                                          SetlistsRepository().updateNotes(
                                            it.id,
                                            v.trim().isEmpty ? null : v.trim(),
                                          ),
                                    ),
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: 110,
                                          child: TextField(
                                            controller: _keyOf(it),
                                            decoration: const InputDecoration(
                                              hintText: 'Tonalité',
                                              isDense: true,
                                              border: InputBorder.none,
                                            ),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: AppColors.primary,
                                                ),
                                            onSubmitted: (v) =>
                                                SetlistsRepository().updateMeta(
                                                  it.id,
                                                  keySignature: v.trim().isEmpty
                                                      ? null
                                                      : v.trim(),
                                                ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 70,
                                          child: TextField(
                                            controller: _capoOf(it),
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(
                                              hintText: 'Capo',
                                              isDense: true,
                                              border: InputBorder.none,
                                            ),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: AppColors.primary,
                                                ),
                                            onSubmitted: (v) =>
                                                SetlistsRepository().updateMeta(
                                                  it.id,
                                                  capo: v.trim().isEmpty
                                                      ? null
                                                      : int.tryParse(v.trim()),
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                trailing: const Icon(Icons.drag_handle),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
