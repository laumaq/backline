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
import '../../core/peaks.dart';
import '../../core/player_service.dart';
import '../auth/auth_providers.dart';
import 'comments_repository.dart';
import 'track_model.dart';
import 'tracks_list_screen.dart';
import 'tracks_repository.dart';

/// Peaks calculés depuis le fichier (8 kHz mono via ffmpeg) puis pyramide.
Future<List<Float32List>> loadPeakPyramid(String fileUrl) async {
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
  return buildPeakPyramid(mono);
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

  @override
  void initState() {
    super.initState();
    _loadPeaks();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadPeaks() async {
    final tracks = ref.read(tracksProvider).valueOrNull ?? [];
    final track = tracks.where((t) => t.id == widget.trackId).firstOrNull;
    if (track == null) return;
    try {
      final pyramid = await loadPeakPyramid(track.fileUrl);
      if (mounted) setState(() => _pyramid = pyramid);
    } catch (e) {
      if (mounted) setState(() => _peaksError = e.toString());
    }
  }

  Future<void> _switchVersion(Track target) async {
    final player = PlayerService.instance;
    final pos = player.currentTrackId == widget.trackId
        ? player.position
        : null;
    final url = await TracksRepository().signedUrl(target.fileUrl);
    await player.toggle(url: url, trackId: target.id, title: target.title);
    if (pos != null) await player.seek(pos);
  }

  Future<void> _addComment(Track track, String authorId) async {
    final content = _commentController.text.trim();
    if (content.isEmpty) return;
    await CommentsRepository().add(
      trackId: track.id,
      authorId: authorId,
      content: content,
      timestamp: _commentTime,
    );
    _commentController.clear();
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
        final track = list.where((t) => t.id == widget.trackId).firstOrNull;
        if (track == null) {
          return const Scaffold(
            body: Center(child: Text('Morceau introuvable.')),
          );
        }
        final versions = list.where((t) => t.title == track.title).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final url = ref.watch(signedUrlProvider(track.fileUrl));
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
                          if (target != null) _switchVersion(target);
                        },
                      ),
                    ),
                  const SizedBox(width: 8),
                  if (track.status != null)
                    Chip(
                      label: Text(
                        statusLabel(track.status),
                        style: const TextStyle(fontSize: 11),
                      ),
                      visualDensity: VisualDensity.compact,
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
                        IconButton.filled(
                          onPressed: () => player.toggle(
                            url: audioUrl,
                            trackId: track.id,
                            title: track.title,
                          ),
                          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${fmt(pos.inMilliseconds / 1000)} / ${fmt(durationSec)}',
                          style: Theme.of(context).textTheme.bodySmall,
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
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                      playedColor: Theme.of(context)
                                          .colorScheme
                                          .tertiary,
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
              Text(
                'Commentaires',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              member.when(
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
                data: (m) => m == null
                    ? const SizedBox.shrink()
                    : Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              decoration: InputDecoration(
                                labelText: 'Nouveau commentaire',
                                suffixText: 'à $_commentTime',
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
                          IconButton.filled(
                            onPressed: () => _addComment(track, m.id),
                            icon: const Icon(Icons.send),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              StreamBuilder<List<TrackComment>>(
                stream: CommentsRepository().watch(track.id),
                builder: (context, snap) {
                  final comments = snap.data ?? [];
                  if (comments.isEmpty) {
                    return Text(
                      'Aucun commentaire.',
                      style: Theme.of(context).textTheme.bodySmall,
                    );
                  }
                  return Column(
                    children: [
                      for (final c in comments.where((c) => c.parentId == null))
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
                            '${c.typeName != null ? ' · ${c.typeName}' : ''}'
                            '${c.resolved ? ' · résolu' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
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

/// Waveform : barres centrées verticalement, partie jouée d'une autre couleur.
class WaveformPainter extends CustomPainter {
  final Float32List peaks;
  final double positionSec;
  final double durationSec;
  final Color color;
  final Color playedColor;

  WaveformPainter({
    required this.peaks,
    required this.positionSec,
    required this.durationSec,
    required this.color,
    required this.playedColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final barW = size.width / peaks.length;
    final playX = durationSec > 0
        ? (positionSec / durationSec) * size.width
        : 0.0;
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < peaks.length; i++) {
      final x = i * barW;
      final h = (peaks[i] * size.height * 0.92).clamp(1.0, size.height);
      paint.color = x <= playX ? playedColor : color.withValues(alpha: 0.45);
      canvas.drawRect(
        Rect.fromLTWH(x, (size.height - h) / 2, barW.clamp(1.0, 3.0), h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant WaveformPainter old) =>
      old.positionSec != positionSec || old.peaks != peaks;
}
