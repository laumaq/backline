// Écran /tracks/:id : détail d'un morceau — waveform (peaks calculés en
// local via ffmpeg + Dart pur), lecture avec seek par tap/glisser, sélecteur
// de version (position conservée), commentaires ancrés en temps réel.

import 'dart:io';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/audio_edit.dart';
import '../../core/format.dart';
import '../../core/group_scope.dart';
import '../../core/peaks.dart';
import '../../core/local_cache.dart';
import '../../core/player_service.dart';
import '../../core/supabase.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/waveform.dart';
import '../auth/auth_providers.dart';
import '../mix/mix_repository.dart';
import 'comments_repository.dart';
import 'track_model.dart';
import 'tracks_list_screen.dart';
import 'tracks_repository.dart';

/// Cache mémoire des pyramides de peaks (évite de redécoder à chaque visite).
final Map<String, List<Float32List>> _peaksCache = {};

/// Peaks calculés depuis le fichier (8 kHz mono via ffmpeg) puis pyramide.
Future<List<Float32List>> loadPeakPyramid(String fileUrl) async {
  final cached = _peaksCache[fileUrl];
  if (cached != null) return cached;
  final bytes = await TracksRepository().downloadBytes(fileUrl);
  final dir = await getTemporaryDirectory();
  final inPath =
      '${dir.path}/peaks-in-${DateTime.now().millisecondsSinceEpoch}.bin';
  final outPath =
      '${dir.path}/peaks-in-${DateTime.now().millisecondsSinceEpoch}.wav';
  await File(inPath).writeAsBytes(bytes);
  final session = await FFmpegKit.execute(
    '-y -i "$inPath" -ar 8000 -ac 1 "$outPath"',
  );
  final rc = await session.getReturnCode();
  if (!ReturnCode.isSuccess(rc)) {
    throw Exception('Décodage pour la waveform en échec ($rc).');
  }
  final wav = decodeWav(await File(outPath).readAsBytes());
  final mono = wav.channels.isEmpty ? Float32List(0) : wav.channels[0];
  final pyramid = buildPeakPyramid(mono);
  _peaksCache[fileUrl] = pyramid;
  return pyramid;
}

class TrackDetailScreen extends ConsumerStatefulWidget {
  final String trackId;
  const TrackDetailScreen({super.key, required this.trackId});

  @override
  ConsumerState<TrackDetailScreen> createState() => _TrackDetailScreenState();
}

class _TrackDetailScreenState extends ConsumerState<TrackDetailScreen> {
  List<Float32List>? _pyramid;
  String? _peaksError;
  final _commentController = TextEditingController();
  String _commentTime = '00:00';
  String? _commentTypeId;
  String? _replyToId;
  bool _unresolvedOnly = false;
  late String _selectedId;

  Future<void> _openMix(
    BuildContext context,
    WidgetRef ref,
    Track track,
  ) async {
    final projects = await MixRepository().fetchProjectsForTrack(track.id);
    if (!context.mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Mix multipiste'),
        children: [
          for (final p in projects)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, p.id),
              child: Text('🎚 ${p.name}'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'new'),
            child: const Text('＋ Nouveau projet de mix'),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'new') {
      final me = ref.read(memberProvider).valueOrNull;
      if (me == null) return;
      final id = await MixRepository().createProject(
        trackId: track.id,
        name: 'Mix ${DateTime.now().toIso8601String().substring(0, 16).replaceAll('T', ' ')}',
        authorId: me.id,
      );
      if (context.mounted) context.push('/mix/$id');
    } else {
      context.push('/mix/$choice');
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedId = widget.trackId;
    _loadPeaks();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadPeaks() async {
    final tracks = ref.read(tracksProvider).valueOrNull ?? [];
    final track = tracks.where((t) => t.id == _selectedId).firstOrNull;
    if (track == null) return;
    try {
      final pyramid = await loadPeakPyramid(track.fileUrl);
      if (mounted && _selectedId == track.id) {
        setState(() {
          _pyramid = pyramid;
          _peaksError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _peaksError = e.toString());
    }
  }

  Future<void> _switchVersion(Track target) async {
    final player = PlayerService.instance;
    final pos = player.currentTrackId == widget.trackId
        ? player.position
        : null;
    final url = await resolvePlayable(target.fileUrl);
    await player.toggle(url: url, trackId: target.id, title: target.title);
    if (pos != null) await player.seek(pos);
  }

  /// Édite l'intitulé de version (version_label) et la date d'enregistrement
  /// de la version affichée.
  Future<void> _editVersionDialog(
    BuildContext context,
    WidgetRef ref,
    Track track,
  ) async {
    final labelController = TextEditingController(text: track.versionLabel ?? '');
    DateTime date = track.date;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Modifier cette version'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Intitulé de version (ex. v2.0)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) setD(() => date = d);
                },
                icon: const Icon(Icons.calendar_today),
                label: Text(frDate(date.toIso8601String().substring(0, 10))),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
    final label = labelController.text.trim();
    disposeControllerAfterDialog(labelController);
    if (ok != true) return;
    final newDate = date.toIso8601String().substring(0, 10);
    if (label == (track.versionLabel ?? '') && newDate == track.recordingDate) {
      return;
    }
    try {
      await supabase
          .from('tracks')
          .update({
            'version_label': label.isEmpty ? null : label,
            'recording_date': newDate,
          })
          .eq('id', track.id);
      ref.invalidate(tracksProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Modification impossible : $e')),
        );
      }
    }
  }

  Future<void> _addComment(Track track, String authorId) async {
    final content = _commentController.text.trim();
    if (content.isEmpty) return;
    await CommentsRepository().add(
      trackId: track.id,
      authorId: authorId,
      content: content,
      timestamp: _commentTime,
      typeId: _commentTypeId,
      parentId: _replyToId,
    );
    _commentController.clear();
    setState(() {
      _replyToId = null;
      _commentTypeId = null;
    });
  }

  Future<void> _editComment(TrackComment c) async {
    final controller = TextEditingController(text: c.content);
    final newContent = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifier le commentaire'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    disposeControllerAfterDialog(controller);
    if (newContent == null || newContent.isEmpty || newContent == c.content) {
      return;
    }
    await CommentsRepository().update(c.id, newContent);
  }

  @override
  Widget build(BuildContext context) {
    final tracks = ref.watch(tracksProvider);
    final member = ref.watch(memberProvider);
    final playerState = ref.watch(playerStateProvider);
    final player = PlayerService.instance;

    return tracks.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Erreur : $e'))),
      data: (list) {
        final track = list.where((t) => t.id == _selectedId).firstOrNull;
        if (track == null) {
          return const Scaffold(
            body: Center(child: Text('Morceau introuvable.')),
          );
        }
        final versions = list.where((t) => t.title == track.title).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final url = ref.watch(playableUrlProvider(track.fileUrl));
        final isCurrent = player.currentTrackId == track.id;
        final playing = isCurrent && playerState.valueOrNull?.playing == true;
        final pos = isCurrent ? player.position : Duration.zero;
        final dur = isCurrent
            ? (player.duration ?? Duration.zero)
            : Duration.zero;
        final durationSec = track.duration ?? (dur.inMilliseconds / 1000);

        return Scaffold(
          appBar: AppBar(
            title: Text(track.title, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Chat du morceau',
                onPressed: () => context.push('/chat/track/${track.id}'),
                icon: const Icon(Icons.forum),
              ),
              IconButton(
                tooltip: 'Mixer (projets de mix)',
                onPressed: () => _openMix(context, ref, track),
                icon: const Icon(Icons.tune),
              ),
              IconButton(
                tooltip: 'Remplacer une section…',
                onPressed: () => context.push('/edit?base=${track.id}'),
                icon: const Icon(Icons.content_cut),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  if (versions.length > 1)
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: track.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Version',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        items: [
                          for (final v in versions)
                            DropdownMenuItem(
                              value: v.id,
                              child: Text(
                                '${frDate(v.recordingDate)}${v.versionLabel != null ? ' · ${v.versionLabel}' : ''}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          final target = versions
                              .where((x) => x.id == v)
                              .firstOrNull;
                          if (target == null) return;
                          setState(() => _selectedId = target.id);
                          _loadPeaks();
                          _switchVersion(target);
                        },
                      ),
                    ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Modifier cette version (intitulé, date)',
                    onPressed: () => _editVersionDialog(context, ref, track),
                    icon: const Icon(Icons.edit_note, size: 22),
                  ),
                  const SizedBox(width: 8),
                  if (track.status != null)
                    StatusChip(
                      status: track.status,
                      label: statusLabel(track.status),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Enregistré le ${frDate(track.recordingDate)}'
                '${track.versionLabel != null ? ' · ${track.versionLabel}' : ''}'
                '${durationSec > 0 ? ' · ${fmtDuration(durationSec)}' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),

              // Waveform + lecture
              url.when(
                loading: () => const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Text(
                  'URL : $e',
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
                data: (audioUrl) => Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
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
                            icon: Icon(
                              playing ? Icons.pause : Icons.play_arrow,
                              size: 30,
                            ),
                            color: AppColors.onPrimary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${fmt(pos.inMilliseconds / 1000)} / ${fmt(durationSec)}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 90,
                      child: _pyramid == null
                          ? Center(
                              child: _peaksError != null
                                  ? Text(
                                      'Waveform indisponible',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    )
                                  : const CircularProgressIndicator(),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final peaks = _pyramid![0];
                                return GestureDetector(
                                  onTapDown: (d) => _seekFromTap(
                                    d.localPosition,
                                    constraints,
                                    peaks,
                                    durationSec,
                                  ),
                                  onPanUpdate: (d) => _seekFromTap(
                                    d.localPosition,
                                    constraints,
                                    peaks,
                                    durationSec,
                                  ),
                                  child: CustomPaint(
                                    size: Size(constraints.maxWidth, 90),
                                    painter: WaveformPainter(
                                      peaks: peaks,
                                      positionSec: pos.inMilliseconds / 1000,
                                      durationSec: durationSec,
                                      baseColor: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                      playedGradient: AppColors.sunGradient,
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Commentaires
              Row(
                children: [
                  Text(
                    'Commentaires',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  FilterChip(
                    label: const Text('Non r\u00e9solus'),
                    selected: _unresolvedOnly,
                    onSelected: (v) => setState(() => _unresolvedOnly = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              member.when(
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
                data: (m) => m == null
                    ? const SizedBox.shrink()
                    : Column(
                        children: [
                          if (_replyToId != null)
                            Row(
                              children: [
                                const Icon(Icons.reply, size: 16),
                                const SizedBox(width: 4),
                                const Text(
                                  'R\u00e9ponse \u00e0 un commentaire',
                                ),
                                const Spacer(),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      setState(() => _replyToId = null),
                                  icon: const Icon(Icons.close, size: 16),
                                ),
                              ],
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _commentController,
                                  decoration: InputDecoration(
                                    labelText: _replyToId != null
                                        ? 'Ta r\u00e9ponse'
                                        : 'Nouveau commentaire',
                                    suffixText: '\u00e0 $_commentTime',
                                    border: const OutlineInputBorder(),
                                  ),
                                  onTap: () {
                                    final p = player.currentTrackId == track.id
                                        ? player.position
                                        : Duration.zero;
                                    _commentTime = fmt(p.inMilliseconds / 1000);
                                  },
                                  onSubmitted: (_) => _addComment(track, m.id),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FutureBuilder<List<Map<String, dynamic>>>(
                                future: () async => supabase
                                    .from('comment_types')
                                    .select('id, name')
                                    .eq('group_id', await currentGroupId())(),
                                builder: (context, snap) {
                                  final types = snap.data ?? [];
                                  return DropdownButton<String>(
                                    value: _commentTypeId,
                                    hint: const Text('Type'),
                                    underline: const SizedBox.shrink(),
                                    items: [
                                      const DropdownMenuItem(
                                        value: null,
                                        child: Text('Aucun'),
                                      ),
                                      for (final t in types)
                                        DropdownMenuItem(
                                          value: t['id'] as String,
                                          child: Text(
                                            (t['name'] ?? '') as String,
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _commentTypeId = v),
                                  );
                                },
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: () => _addComment(track, m.id),
                                icon: const Icon(Icons.send),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              StreamBuilder<List<TrackComment>>(
                stream: CommentsRepository().watch(track.id),
                builder: (context, snap) {
                  final all = snap.data ?? [];
                  final roots = all
                      .where((c) => c.parentId == null)
                      .where((c) => !_unresolvedOnly || !c.resolved)
                      .toList();
                  List<TrackComment> repliesOf(String id) =>
                      all.where((c) => c.parentId == id).toList();
                  if (roots.isEmpty) {
                    return Text(
                      'Aucun commentaire.',
                      style: Theme.of(context).textTheme.bodySmall,
                    );
                  }
                  final myId = member.valueOrNull?.id;
                  return Column(
                    children: [
                      for (final c in roots) ...[
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: c.timestamp != null
                              ? TextButton(
                                  onPressed: () {
                                    final sec = tsToSec(c.timestamp!);
                                    if (player.currentTrackId == track.id) {
                                      player.seek(
                                        Duration(
                                          milliseconds: (sec * 1000).round(),
                                        ),
                                      );
                                    }
                                  },
                                  child: Text(
                                    c.timestamp!,
                                    style: const TextStyle(
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                )
                              : const Icon(Icons.comment_outlined, size: 20),
                          title: Text(c.content),
                          subtitle: Text(
                            '${c.authorName ?? '?'}'
                            '${c.typeName != null ? ' \u00b7 ${c.typeName}' : ''}'
                            '${c.resolved ? ' \u00b7 r\u00e9solu' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: c.resolved
                                    ? 'Marquer non r\u00e9solu'
                                    : 'Marquer r\u00e9solu',
                                icon: Icon(
                                  c.resolved
                                      ? Icons.check_circle
                                      : Icons.check_circle_outline,
                                  size: 20,
                                  color: c.resolved
                                      ? Theme.of(
                                          context,
                                        ).extension<BacklineTheme>()!.success
                                      : null,
                                ),
                                onPressed: () => CommentsRepository()
                                    .setResolved(c.id, !c.resolved),
                              ),
                              IconButton(
                                tooltip: 'R\u00e9pondre',
                                icon: const Icon(Icons.reply, size: 20),
                                onPressed: () =>
                                    setState(() => _replyToId = c.id),
                              ),
                              if (c.authorId == myId) ...[
                                IconButton(
                                  tooltip: 'Modifier',
                                  icon: const Icon(Icons.edit, size: 20),
                                  onPressed: () => _editComment(c),
                                ),
                                IconButton(
                                  tooltip: 'Supprimer',
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 20,
                                    color: Colors.red,
                                  ),
                                  onPressed: () =>
                                      CommentsRepository().remove(c.id),
                                ),
                              ],
                            ],
                          ),
                        ),
                        for (final r in repliesOf(c.id))
                          Padding(
                            padding: const EdgeInsets.only(left: 32),
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.subdirectory_arrow_right,
                                size: 16,
                              ),
                              title: Text(
                                r.content,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              subtitle: Text(
                                r.authorName ?? '?',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _seekFromTap(
    Offset local,
    BoxConstraints constraints,
    Float32List peaks,
    double durationSec,
  ) {
    if (durationSec <= 0) return;
    final player = PlayerService.instance;
    final frac = (local.dx / constraints.maxWidth).clamp(0.0, 1.0);
    player.seek(Duration(milliseconds: (frac * durationSec * 1000).round()));
  }
}
