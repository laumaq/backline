import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// Lecteur audio global exposé via audio_service : contrôles média sur
/// l'écran verrouillé + notification, et la lecture continue quand l'écran
/// s'éteint (service foreground mediaPlayback côté Android).
/// Un seul morceau joue à la fois, la lecture continue entre les écrans.
class PlayerService extends BaseAudioHandler with SeekHandler {
  PlayerService._() {
    _player.playbackEventStream.listen(_updatePlaybackState);
  }

  static final PlayerService instance = PlayerService._();

  final AudioPlayer _player = AudioPlayer();

  /// id du morceau en cours de chargement/lecture
  String? currentTrackId;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<SequenceState?> get sequenceStateStream => _player.sequenceStateStream;

  bool get playing => _player.playing;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;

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
        album: 'Black Sun Act',
        duration: _player.duration,
      ),
    );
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
      currentTrackId = trackId;
      await _player.setUrl(url);
      _setMediaItem(trackId: trackId, title: title);
    }
    await _player.play();
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    currentTrackId = null;
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  Future<void> dispose() => _player.dispose();
}
