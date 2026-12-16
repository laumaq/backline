import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/format.dart';
import '../../core/player_service.dart';
import '../../core/supabase.dart';
import 'track_model.dart';
import 'tracks_repository.dart';

final tracksProvider = FutureProvider<List<Track>>(
  (ref) => TracksRepository().fetchAll(),
);

final playerStateProvider = StreamProvider<PlayerState>(
  (ref) => PlayerService.instance.playerStateStream,
);

final signedUrlProvider = FutureProvider.family<String, String>(
  (ref, fileUrl) => TracksRepository().signedUrl(fileUrl),
);

/// Home de l'app : morceaux groupés par titre, dernière version en avant,
/// lecteur inline (un seul morceau joue à la fois).
class TracksListScreen extends ConsumerStatefulWidget {
  const TracksListScreen({super.key});

  @override
  ConsumerState<TracksListScreen> createState() => _TracksListScreenState();
}

class _TracksListScreenState extends ConsumerState<TracksListScreen> {
  String _query = '';
  String _statusFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final tracks = ref.watch(tracksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Morceaux'),
        actions: [
          IconButton(
            tooltip: 'Enregistrer un morceau',
            onPressed: () => context.push('/record'),
            icon: const Icon(Icons.mic),
          ),
          IconButton(
            tooltip: 'Ajouter un fichier audio',
            onPressed: () => context.push('/upload'),
            icon: const Icon(Icons.audio_file),
          ),
          PopupMenuButton<String>(
            tooltip: 'Plus',
            onSelected: (v) => context.push('/$v'),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'chat',
                child: ListTile(
                  leading: Icon(Icons.forum),
                  title: Text('Chat'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'setlists',
                child: ListTile(
                  leading: Icon(Icons.playlist_play),
                  title: Text('Setlists'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'tasks',
                child: ListTile(
                  leading: Icon(Icons.task_alt),
                  title: Text('Tâches'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'planning',
                child: ListTile(
                  leading: Icon(Icons.calendar_month),
                  title: Text('Planning'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
            icon: const Icon(Icons.more_vert),
          ),
          IconButton(
            tooltip: 'Remplacer une section…',
            onPressed: () => context.push('/edit'),
            icon: const Icon(Icons.content_cut),
          ),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: () => supabase.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: tracks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (list) {
          final q = _query.trim().toLowerCase();
          final filtered = list.where((t) {
            if (_statusFilter != 'all' &&
                (t.status ?? 'draft') != _statusFilter) {
              return false;
            }
            if (q.isEmpty) return true;
            return t.title.toLowerCase().contains(q) ||
                (t.keySignature ?? '').toLowerCase().contains(q) ||
                (t.tags ?? []).any((tag) => tag.toLowerCase().contains(q));
          }).toList();
          if (filtered.isEmpty) {
            return const Center(child: Text('Aucun morceau.'));
          }
          final groups = TracksRepository.groupByTitle(filtered);
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: groups.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          decoration: const InputDecoration(
                            hintText: 'Rechercher (titre, tag, tonalité)…',
                            prefixIcon: Icon(Icons.search),
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: _statusFilter,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'all', child: Text('Tous')),
                          DropdownMenuItem(
                            value: 'draft',
                            child: Text('Brouillon'),
                          ),
                          DropdownMenuItem(
                            value: 'in_progress',
                            child: Text('En travail'),
                          ),
                          DropdownMenuItem(
                            value: 'validated',
                            child: Text('Validé'),
                          ),
                          DropdownMenuItem(
                            value: 'set_ready',
                            child: Text('Prêt set'),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _statusFilter = v ?? 'all'),
                      ),
                    ],
                  ),
                );
              }
              final entry = groups[i - 1];
              final versions = entry.value;
              return _TrackGroup(title: entry.key, versions: versions);
            },
          );
        },
      ),
    );
  }
}

class _TrackGroup extends ConsumerWidget {
  final String title;
  final List<Track> versions;
  const _TrackGroup({required this.title, required this.versions});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = versions.first;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => context.push('/tracks/${latest.id}'),
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                if (latest.status != null)
                  Chip(
                    label: Text(
                      statusLabel(latest.status),
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                const SizedBox(width: 8),
                Text(
                  '${versions.length} version${versions.length > 1 ? 's' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Dernier : ${frDate(latest.recordingDate)}'
              '${latest.versionLabel != null ? ' · ${latest.versionLabel}' : ''}'
              '${latest.duration != null ? ' · ${fmtDuration(latest.duration!)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            _PlayRow(track: latest),
            if (versions.length > 1)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  '${versions.length - 1} version(s) précédente(s)',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                children: [
                  for (final v in versions.skip(1))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${frDate(v.recordingDate)}'
                            '${v.versionLabel != null ? ' · ${v.versionLabel}' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          _PlayRow(track: v),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Bouton play/pause + barre de progression pour une version.
class _PlayRow extends ConsumerWidget {
  final Track track;
  const _PlayRow({required this.track});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(signedUrlProvider(track.fileUrl));
    final playerState = ref.watch(playerStateProvider);
    final player = PlayerService.instance;
    final isCurrent = player.currentTrackId == track.id;
    final playing = isCurrent && playerState.valueOrNull?.playing == true;

    return url.when(
      loading: () => const SizedBox(
        height: 40,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'URL : $e',
        style: const TextStyle(color: Colors.red, fontSize: 12),
      ),
      data: (audioUrl) => Row(
        children: [
          IconButton.filled(
            onPressed: () => player.toggle(
              url: audioUrl,
              trackId: track.id,
              title: track.title,
            ),
            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
          ),
          const SizedBox(width: 8),
          Expanded(child: _ProgressBar(trackId: track.id)),
          IconButton(
            tooltip: 'Remplacer une section de cette version…',
            onPressed: () => context.push('/edit?base=${track.id}'),
            icon: const Icon(Icons.content_cut, size: 20),
          ),
          IconButton(
            tooltip: 'Renommer cette version',
            onPressed: () => _renameDialog(context, ref, track),
            icon: const Icon(Icons.edit, size: 20),
          ),
          IconButton(
            tooltip: 'Supprimer cette version',
            onPressed: () => _deleteDialog(context, ref, track),
            icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
          ),
        ],
      ),
    );
  }
}

/// Dialogue de renommage (met \u00e0 jour tracks.title, option \u00ab toutes les
/// versions du m\u00eame titre \u00bb comme sur le web).
Future<void> _renameDialog(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  final controller = TextEditingController(text: track.title);
  var allVersions = true;
  final result = await showDialog<(String, bool)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Renommer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nouveau titre',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) =>
                  Navigator.of(ctx).pop((v.trim(), allVersions)),
            ),
            CheckboxListTile(
              value: allVersions,
              onChanged: (v) => setState(() => allVersions = v ?? true),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'Toutes les versions de \u00ab ${track.title} \u00bb',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop((controller.text.trim(), allVersions)),
            child: const Text('OK'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  if (result == null) return;
  final (newTitle, applyToAll) = result;
  if (newTitle.isEmpty || newTitle == track.title) return;
  if (applyToAll) {
    await supabase
        .from('tracks')
        .update({'title': newTitle})
        .eq('title', track.title);
  } else {
    await supabase
        .from('tracks')
        .update({'title': newTitle})
        .eq('id', track.id);
  }
  ref.invalidate(tracksProvider);
}

/// Dialogue de suppression d'une version (avec ses commentaires).
Future<void> _deleteDialog(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Supprimer la version ?'),
      content: Text(
        '\u00ab ${track.title} \u00bb (${frDate(track.recordingDate)}'
        '${track.versionLabel != null ? ' \u00b7 ${track.versionLabel}' : ''}) '
        'et ses commentaires seront supprim\u00e9s d\u00e9finitivement.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Supprimer'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  await supabase.from('comments').delete().eq('track_id', track.id);
  await supabase.from('tracks').delete().eq('id', track.id);
  ref.invalidate(tracksProvider);
}

class _ProgressBar extends ConsumerWidget {
  final String trackId;
  const _ProgressBar({required this.trackId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = PlayerService.instance;
    if (player.currentTrackId != trackId) {
      return const SizedBox.shrink();
    }
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      builder: (context, pos) {
        return StreamBuilder<Duration?>(
          stream: player.durationStream,
          builder: (context, dur) {
            final p = pos.data ?? Duration.zero;
            final d = dur.data ?? Duration.zero;
            final value = d.inMilliseconds > 0
                ? (p.inMilliseconds / d.inMilliseconds).clamp(0.0, 1.0)
                : 0.0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: value),
                const SizedBox(height: 2),
                Text(
                  '${fmt(p.inMilliseconds / 1000)} / ${fmt(d.inMilliseconds / 1000)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        );
      },
    );
  }
}
