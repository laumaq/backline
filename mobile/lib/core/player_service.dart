import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Une entrée de la file d'attente : id + titre + résolveur d'URL signée
/// (résolu paresseusement à la lecture, les URLs signées expirent en 1 h).
class QueueEntry {
  final String trackId;
  final String title;
  final Future<String> Function() resolveUrl;
  const QueueEntry({
    required this.trackId,
    required this.title,
    required this.resolveUrl,
  });
}

/// Lecteur audio global exposé via audio_service : contrôles média sur
/// l'écran verrouillé + notification, et la lecture continue quand l'app
/// passe en arrière-plan (service foreground mediaPlayback).
/// Gère une file d'attente (queue) : playQueue / next / previous, et une
/// « playlist implicite » à un morceau quand on joue un morceau seul.
class PlayerService extends BaseAudioHandler with SeekHandler {
  PlayerService._() {
    _player.playbackEventStream.listen(_onPlaybackEvent);
    _startWatchdog();
  }

  static final PlayerService instance = PlayerService._();

  AudioPlayer _player = AudioPlayer();

  /// id du morceau en cours de chargement/lecture (notifié pour l'UI)
  final ValueNotifier<String?> currentTrackIdNotifier = ValueNotifier(null);
  String? get currentTrackId => currentTrackIdNotifier.value;
  set currentTrackId(String? v) => currentTrackIdNotifier.value = v;

  /// File d'attente courante (playlist en cours de lecture).
  final ValueNotifier<List<QueueEntry>> trackQueue = ValueNotifier([]);
  final ValueNotifier<int> queuePos = ValueNotifier(-1);

  String? _lastUrl;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<SequenceState?> get sequenceStateStream => _player.sequenceStateStream;

  bool get playing => _player.playing;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;

  void _onPlaybackEvent(PlaybackEvent event) {
    _updatePlaybackState(event);
    if (event.processingState == ProcessingState.completed) {
      _onCompleted();
    }
  }

  void _updatePlaybackState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.stop,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[event.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: event.bufferedPosition,
        speed: _player.speed,
        queueIndex: event.currentIndex,
      ),
    );
  }

  void _setMediaItem({required String trackId, String? title}) {
    mediaItem.add(
      MediaItem(
        id: trackId,
        title: title ?? trackId,
        album: 'Backline',
        duration: _player.duration,
      ),
    );
  }

  /// Joue une file d'attente complète (ex. setlist) à partir de startIndex.
  Future<void> playQueue(List<QueueEntry> entries, {int startIndex = 0}) async {
    if (entries.isEmpty) return;
    trackQueue.value = entries;
    queuePos.value = startIndex.clamp(0, entries.length - 1);
    await _playEntry(entries[queuePos.value]);
  }

  /// Joue un morceau seul : crée la playlist implicite à un élément.
  Future<void> playEntry(QueueEntry entry) => playQueue([entry]);

  /// Ajoute un morceau en fin de file (démarre la lecture si rien ne joue).
  Future<void> enqueue(QueueEntry entry) async {
    if (currentTrackId == null) {
      await playEntry(entry);
      return;
    }
    trackQueue.value = [...trackQueue.value, entry];
  }

  /// Insère un morceau juste après le morceau courant (« écouter juste après »).
  Future<void> playNext(QueueEntry entry) async {
    if (currentTrackId == null) {
      await playEntry(entry);
      return;
    }
    final at = (queuePos.value + 1).clamp(0, trackQueue.value.length);
    final q = [...trackQueue.value];
    q.insert(at, entry);
    trackQueue.value = q;
  }

  /// Joue (ou met en pause si c'est déjà le morceau courant et qu'il joue).
  Future<void> toggle({
    required String url,
    required String trackId,
    String? title,
  }) async {
    if (currentTrackId == trackId && _player.playing) {
      await _player.pause();
      return;
    }
    if (currentTrackId != trackId) {
      await playEntry(
        QueueEntry(trackId: trackId, title: title ?? trackId, resolveUrl: () async => url),
      );
      return;
    }
    await _player.play();
  }

  Future<void> _playEntry(QueueEntry entry) async {
    currentTrackId = entry.trackId;
    final url = await entry.resolveUrl();
    _lastUrl = url;
    if (url.startsWith('http')) {
      await _player.setUrl(url);
    } else {
      // Chemin de fichier local (cache audio, option /settings).
      await _player.setFilePath(url);
    }
    _setMediaItem(trackId: entry.trackId, title: entry.title);
    await _player.play();
  }

  /// Fin de morceau : avance dans la file, ou arrête si c'était le dernier.
  void _onCompleted() {
    final q = trackQueue.value;
    if (q.length > 1 && queuePos.value < q.length - 1) {
      next();
    } else {
      stop();
    }
  }

  /// Morceau suivant de la file (boucle en fin de liste).
  Future<void> next() async {
    final q = trackQueue.value;
    if (q.isEmpty) return;
    final i = (queuePos.value + 1) % q.length;
    queuePos.value = i;
    await _playEntry(q[i]);
  }

  /// Morceau précédent (si on est à plus de 3 s, on recommence le morceau).
  Future<void> previous() async {
    final q = trackQueue.value;
    if (q.isEmpty) return;
    if (_player.position.inSeconds > 3) {
      await _player.seek(Duration.zero);
      return;
    }
    final i = (queuePos.value - 1) % q.length;
    queuePos.value = i;
    await _playEntry(q[i]);
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    currentTrackId = null;
    trackQueue.value = [];
    queuePos.value = -1;
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  @override
  Future<void> skipToNext() => next();

  @override
  Future<void> skipToPrevious() => previous();

  // ------------------------------------------------------------------
  // Watchdog anti-blocage : si le player dit « playing » mais que la
  // position n'avance plus (perte de focus/route audio en arrière-plan),
  // on recrée le player et on reprend la lecture au même endroit.
  Timer? _watchdog;

  void _startWatchdog() {
    Duration? lastPos;
    var sameCount = 0;
    _watchdog = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_player.playing || currentTrackId == null || _lastUrl == null) {
        sameCount = 0;
        lastPos = null;
        return;
      }
      final p = _player.position;
      if (lastPos != null && p == lastPos) {
        sameCount++;
        if (sameCount >= 2) {
          sameCount = 0;
          _recover();
        }
      } else {
        sameCount = 0;
        lastPos = p;
      }
    });
  }

  Future<void> _recover() async {
    final url = _lastUrl;
    final pos = _player.position;
    final id = currentTrackId;
    if (url == null || id == null) return;
    try {
      await _player.dispose();
    } catch (_) {}
    _player = AudioPlayer();
    _player.playbackEventStream.listen(_onPlaybackEvent);
    try {
      if (url.startsWith('http')) {
        await _player.setUrl(url);
      } else {
        await _player.setFilePath(url);
      }
      _setMediaItem(trackId: id, title: trackQueue.value
          .where((e) => e.trackId == id)
          .map((e) => e.title)
          .firstOrNull);
      await _player.seek(pos);
      await _player.play();
    } catch (_) {
      // si la recovery échoue, on laisse le player arrêté proprement
      currentTrackId = null;
    }
  }

  Future<void> dispose() async {
    _watchdog?.cancel();
    await _player.dispose();
  }
}
