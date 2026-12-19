import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/tracks/tracks_list_screen.dart';
import '../player_service.dart';
import '../theme/app_colors.dart';
import 'cover.dart';

/// Bandeau « now playing » à bords arrondis, flottant au-dessus de la barre de
/// navigation. Cliquer ouvre le lecteur plein écran (/now-playing) avec la
/// file d'attente. Visible dès qu'un morceau est chargé dans le lecteur global.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = PlayerService.instance;
    return ValueListenableBuilder<String?>(
      valueListenable: player.currentTrackIdNotifier,
      builder: (context, currentId, _) {
        if (currentId == null) return const SizedBox.shrink();
    final playerState = ref.watch(playerStateProvider);
    final tracks = ref.watch(tracksProvider).valueOrNull ?? [];
    final track = tracks
        .where((t) => t.id == player.currentTrackId)
        .firstOrNull;
    final playing = playerState.valueOrNull?.playing == true;
    final queueLen = player.trackQueue.value.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: AppColors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/now-playing'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  left: 10,
                  right: 4,
                  top: 6,
                  bottom: 6,
                ),
                child: Row(
                  children: [
                    TrackCover(title: track?.title ?? '?', size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track?.title ?? 'Morceau',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.onSurface,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          StreamBuilder<Duration>(
                            stream: player.positionStream,
                            builder: (context, pos) {
                              final p = pos.data ?? Duration.zero;
                              final d = player.duration ?? Duration.zero;
                              String fmt(Duration x) =>
                                  '${x.inMinutes.remainder(60).toString().padLeft(2, '0')}:${(x.inSeconds % 60).toString().padLeft(2, '0')}';
                              return Text(
                                queueLen > 1
                                    ? '${fmt(p)} / ${fmt(d)} · file ${player.queuePos.value + 1}/$queueLen'
                                    : '${fmt(p)} / ${fmt(d)}',
                                style: const TextStyle(
                                  color: AppColors.onSurfaceVariant,
                                  fontSize: 11,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        if (playing) {
                          player.pause();
                        } else {
                          player.play();
                        }
                      },
                      icon: Icon(
                        playing ? Icons.pause_circle : Icons.play_circle,
                        size: 36,
                      ),
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
              StreamBuilder<Duration>(
                stream: player.positionStream,
                builder: (context, pos) {
                  final p = pos.data ?? Duration.zero;
                  final d = player.duration ?? Duration.zero;
                  final v = d.inMilliseconds > 0
                      ? (p.inMilliseconds / d.inMilliseconds).clamp(0.0, 1.0)
                      : 0.0;
                  return ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(16),
                    ),
                    child: LinearProgressIndicator(
                      value: v,
                      minHeight: 3,
                      backgroundColor: AppColors.surfaceContainerHigh,
                      valueColor: const AlwaysStoppedAnimation(
                        AppColors.primary,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
        );
      },
    );
  }
}
