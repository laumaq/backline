// Écran /now-playing : lecteur plein écran — cover, contrôles
// (précédent / play-pause / suivant), seek, et la file d'attente
// (« playlist en cours ») dont on peut relancer chaque morceau.

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/player_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/cover.dart';
import '../tracks/tracks_list_screen.dart';

class NowPlayingScreen extends ConsumerWidget {
  const NowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = PlayerService.instance;
    final playerState = ref.watch(playerStateProvider);
    final tracks = ref.watch(tracksProvider).valueOrNull ?? [];
    final q = player.trackQueue.value;
    final idx = player.queuePos.value;
    final currentId = player.currentTrackId;
    final current = q.where((e) => e.trackId == currentId).firstOrNull;
    final track = tracks.where((t) => t.id == currentId).firstOrNull;
    final title = track?.title ?? current?.title ?? '—';
    final playing = playerState.valueOrNull?.playing == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('En lecture'),
        centerTitle: true,
        actions: [
          if (track != null)
            IconButton(
              tooltip: 'Voir le morceau',
              onPressed: () => context.push('/tracks/${track.id}'),
              icon: const Icon(Icons.music_note),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(child: TrackCover(title: title, size: 220)),
          const SizedBox(height: 20),
          Center(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              q.length > 1
                  ? 'File d’attente · ${idx + 1}/${q.length}'
                  : 'Morceau seul',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 16),
          _SeekBar(),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: q.length > 1 ? player.previous : null,
                icon: const Icon(Icons.skip_previous, size: 36),
              ),
              const SizedBox(width: 12),
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  gradient: AppColors.sunGradient,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: () {
                    if (playing) {
                      player.pause();
                    } else {
                      player.play();
                    }
                  },
                  icon: Icon(
                    playing ? Icons.pause : Icons.play_arrow,
                    size: 40,
                  ),
                  color: AppColors.onPrimary,
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                onPressed: q.length > 1 ? player.next : null,
                icon: const Icon(Icons.skip_next, size: 36),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const _QueueSection(),
        ],
      ),
    );
  }
}

/// File d'attente « playlist en cours » — réactive : se met à jour si une
/// playlist (setlist, liste de morceaux) est lancée pendant l'affichage.
class _QueueSection extends ConsumerWidget {
  const _QueueSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = PlayerService.instance;
    final playing = ref.watch(playerStateProvider).valueOrNull?.playing == true;
    return ValueListenableBuilder<List<QueueEntry>>(
      valueListenable: player.trackQueue,
      builder: (context, q, _) {
        if (q.isEmpty) return const SizedBox.shrink();
        return ValueListenableBuilder<int>(
          valueListenable: player.queuePos,
          builder: (context, idx, _) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PLAYLIST EN COURS',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < q.length; i++)
                  Card(
                    color: i == idx
                        ? AppColors.primaryContainer
                        : AppColors.surfaceContainer,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: i == idx
                            ? AppColors.primary
                            : AppColors.surfaceContainerHighest,
                        foregroundColor: i == idx
                            ? AppColors.onPrimary
                            : AppColors.onSurfaceVariant,
                        child: i == idx && playing
                            ? const Icon(Icons.pause, size: 18)
                            : Text('${i + 1}'),
                      ),
                      title: Text(
                        q[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: i == idx ? FontWeight.w700 : null,
                        ),
                      ),
                      trailing: i == idx
                          ? const Icon(Icons.graphic_eq, color: AppColors.primary)
                          : null,
                      onTap: () => player.playQueue(q, startIndex: i),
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

/// Barre de progression seekable avec temps tabulaires.
class _SeekBar extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = PlayerService.instance;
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
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: AppColors.primary,
                    inactiveTrackColor: AppColors.surfaceContainerHighest,
                    thumbColor: AppColors.primary,
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 18,
                    ),
                    trackHeight: 4,
                  ),
                  child: Slider(
                    value: value,
                    onChanged: (v) => player.seek(
                      Duration(
                        milliseconds: (v * d.inMilliseconds).round(),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Text(
                      fmt(p.inMilliseconds / 1000),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      fmt(d.inMilliseconds / 1000),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}
