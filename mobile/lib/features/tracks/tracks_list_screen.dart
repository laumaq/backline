import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shimmer/shimmer.dart';

import '../../core/widgets/app_drawer.dart';
import '../../core/format.dart';
import '../../core/group_scope.dart';
import '../../core/player_service.dart';
import '../../core/supabase.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/cover.dart';
import '../../core/local_cache.dart';
import '../../core/widgets/states.dart';
import '../setlists/setlist_detail_screen.dart';
import '../setlists/setlists_repository.dart';
import '../setlists/setlists_screen.dart';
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

/// Source lisible par le lecteur : URL signée (streaming) ou fichier local
/// mis en cache, selon l'option /settings « télécharger en local ».
final playableUrlProvider = FutureProvider.family<String, String>(
  (ref, fileUrl) => resolvePlayable(fileUrl),
);

const _statusFilters = [
  ('all', 'Tous'),
  ('draft', 'Brouillon'),
  ('in_progress', 'En travail'),
  ('validated', 'Validé'),
  ('set_ready', 'Prêt set'),
];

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
      drawer: const AppDrawer(),
      appBar: AppBar(
        leading: const MenuButton(),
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
        ],
      ),
      body: tracks.when(
        loading: () => const _TracksSkeleton(),
        error: (e, _) => Center(child: ErrorBox(message: 'Erreur : $e')),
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
                (t.tags).any((tag) => tag.toLowerCase().contains(q));
          }).toList();
          final groups = TracksRepository.groupByTitle(filtered);
          if (groups.isEmpty) {
            return EmptyState(
              icon: Icons.music_off,
              message: q.isEmpty
                  ? 'Aucun morceau pour l’instant.'
                  : 'Aucun résultat pour « $q ».',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: groups.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Rechercher (titre, tag, tonalité)…',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                );
              }
              if (i == 1) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final f in _statusFilters)
                        ChoiceChip(
                          label: Text(f.$2),
                          selected: _statusFilter == f.$1,
                          onSelected: (_) =>
                              setState(() => _statusFilter = f.$1),
                        ),
                    ],
                  ),
                );
              }
              final entry = groups[i - 2];
              return _TrackGroup(title: entry.key, versions: entry.value);
            },
          );
        },
      ),
    );
  }
}

class _TracksSkeleton extends StatelessWidget {
  const _TracksSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.surfaceContainer,
      highlightColor: AppColors.surfaceContainerHigh,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 5,
        itemBuilder: (context, i) => Container(
          height: 110,
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
        ),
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
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => context.push('/tracks/${latest.id}'),
                  child: TrackCover(title: title, size: 64),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: InkWell(
                    onTap: () => context.push('/tracks/${latest.id}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            if (latest.status != null)
                              StatusChip(
                                status: latest.status,
                                label: statusLabel(latest.status),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Chip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              label: Text(
                                latest.versionLabel != null
                                    ? 'v${latest.versionLabel} · ${frDate(latest.recordingDate)}'
                                    : frDate(latest.recordingDate),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            if (latest.duration != null)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                avatar: const Icon(Icons.schedule, size: 14),
                                label: Text(
                                  fmtDuration(latest.duration!),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            if (versions.length > 1)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                avatar: const Icon(Icons.layers, size: 14),
                                label: Text(
                                  '${versions.length} versions',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _PlayRow(track: latest),
            if (versions.length > 1)
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  title: Text(
                    '${versions.length - 1} version(s) précédente(s)',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  children: [
                    for (final v in versions.skip(1))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _PlayRow(
                          track: v,
                          label: '${frDate(v.recordingDate)}'
                              '${v.versionLabel != null ? ' · ${v.versionLabel}' : ''}',
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bouton play circulaire + barre de progression + menu d'actions version.
class _PlayRow extends ConsumerWidget {
  final Track track;
  final String? label;
  const _PlayRow({required this.track, this.label});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(playableUrlProvider(track.fileUrl));
    final playerState = ref.watch(playerStateProvider);
    final player = PlayerService.instance;
    final isCurrent = player.currentTrackId == track.id;
    final playing = isCurrent && playerState.valueOrNull?.playing == true;

    return url.when(
      loading: () => const SizedBox(
        height: 40,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => ErrorBox(message: 'URL : $e'),
      data: (audioUrl) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) ...[
            Text(
              label!,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 2),
          ],
          Row(
            children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: AppColors.sunGradient,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: () => player.toggle(
                    url: audioUrl,
                    trackId: track.id,
                    title: track.title,
                  ),
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                  color: AppColors.onPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _ProgressBar(trackId: track.id)),
              PopupMenuButton<String>(
                tooltip: 'Actions sur cette version',
                icon: const Icon(Icons.more_vert, size: 20),
                onSelected: (v) {
                  if (v == 'edit') context.push('/edit?base=${track.id}');
                  if (v == 'rename') _renameDialog(context, ref, track);
                  if (v == 'delete') _deleteDialog(context, ref, track);
                  if (v == 'enqueue') _enqueue(context, ref, track);
                  if (v == 'play_next') _playNextTrack(context, ref, track);
                  if (v == 'to_setlist')
                    _addToSetlistDialog(context, ref, track);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'play_next',
                    child: ListTile(
                      leading: Icon(Icons.playlist_play),
                      title: Text('Écouter juste après'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'enqueue',
                    child: ListTile(
                      leading: Icon(Icons.queue_music),
                      title: Text('Ajouter à la liste de lecture'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'to_setlist',
                    child: ListTile(
                      leading: Icon(Icons.playlist_add),
                      title: Text('Ajouter à une setlist…'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      leading: Icon(Icons.content_cut),
                      title: Text('Remplacer une section…'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'rename',
                    child: ListTile(
                      leading: Icon(Icons.edit),
                      title: Text('Renommer'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading:
                          Icon(Icons.delete_outline, color: AppColors.error),
                      title: Text(
                        'Supprimer',
                        style: TextStyle(color: AppColors.error),
                      ),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Point d'entrée testable pour le dialogue de renommage.
@visibleForTesting
Future<void> renameDialogForTest(
  BuildContext context,
  WidgetRef ref,
  Track track,
) =>
    _renameDialog(context, ref, track);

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
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nouveau titre'),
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
  disposeControllerAfterDialog(controller);
  if (result == null) return;
  final (newTitle, applyToAll) = result;
  if (newTitle.isEmpty || newTitle == track.title) return;
  try {
    if (applyToAll) {
      await supabase
          .from('tracks')
          .update({'title': newTitle})
          .eq('title', track.title)
          .eq('group_id', await currentGroupId());
    } else {
      await supabase
          .from('tracks')
          .update({'title': newTitle}).eq('id', track.id);
    }
    ref.invalidate(tracksProvider);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Renommage impossible : $e')),
      );
    }
  }
}

QueueEntry _entryOf(Track track) => QueueEntry(
      trackId: track.id,
      title: track.title,
      resolveUrl: () => resolvePlayable(track.fileUrl),
    );

/// « Ajouter à la liste de lecture » : en fin de file (démarre si rien ne joue).
Future<void> _enqueue(BuildContext context, WidgetRef ref, Track track) async {
  try {
    await PlayerService.instance.enqueue(_entryOf(track));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${track.title} » ajouté à la file')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ajout impossible : $e')),
      );
    }
  }
}

/// « Écouter juste après » : inséré juste après le morceau en cours.
Future<void> _playNextTrack(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  try {
    await PlayerService.instance.playNext(_entryOf(track));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${track.title} » passera juste après')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ajout impossible : $e')),
      );
    }
  }
}

/// « Ajouter à une setlist… » : choisit une setlist (ou en crée une), ajoute
/// la version donnée en fin de setlist.
Future<void> _addToSetlistDialog(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  final setlists = ref.read(setlistsProvider).valueOrNull ?? [];
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Ajouter à une setlist'),
      children: [
        for (final s in setlists)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, s.id),
            child: Text(s.name),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'new'),
          child: const Text('＋ Nouvelle setlist…'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  String setlistId = choice;
  if (choice == 'new') {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle setlist'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nom'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameController.text.trim()),
            child: const Text('Créer'),
          ),
        ],
      ),
    );
    disposeControllerAfterDialog(nameController);
    if (name == null || name.isEmpty || !context.mounted) return;
    try {
      setlistId = await SetlistsRepository().create(name);
      ref.invalidate(setlistsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Création impossible : $e')),
        );
      }
      return;
    }
  }
  try {
    final items = await SetlistsRepository().fetchItems(setlistId);
    await SetlistsRepository().addItem(setlistId, track.id, items.length);
    ref.invalidate(setlistItemsProvider(setlistId));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${track.title} » ajouté à la setlist')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ajout impossible : $e')),
      );
    }
  }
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
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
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
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
