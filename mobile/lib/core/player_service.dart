import 'package:just_audio/just_audio.dart';

/// Lecteur audio global (un seul morceau joue à la fois, la lecture continue
/// quand on change d'écran).
class PlayerService {
  PlayerService._();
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

  /// Joue (ou met en pause si c'est déjà le morceau courant et qu'il joue).
  Future<void> toggle({required String url, required String trackId}) async {
    if (currentTrackId == trackId && _player.playing) {
      await _player.pause();
      return;
    }
    if (currentTrackId != trackId) {
      currentTrackId = trackId;
      await _player.setUrl(url);
    }
    await _player.play();
  }

  Future<void> pause() => _player.pause();
  Future<void> seek(Duration d) => _player.seek(d);
  Future<void> dispose() => _player.dispose();
}
