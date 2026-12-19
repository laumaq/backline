// Écran /metro — métronome : scheduler lookahead sur l'horloge système,
// clic WAV généré (pur Dart) joué via just_audio, accent sur le 1er temps,
// tap tempo. Cœurs purs dans core/metro.dart (testés).

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/metro.dart';
import '../../core/widgets/app_drawer.dart';
import '../../l10n/app_localizations.dart';

class MetroScreen extends StatefulWidget {
  const MetroScreen({super.key});

  @override
  State<MetroScreen> createState() => _MetroScreenState();
}

class _MetroScreenState extends State<MetroScreen> {
  int _bpm = 100;
  int _beatsPerBar = 4;
  bool _playing = false;
  int _currentBeat = -1;
  final List<int> _taps = [];

  final _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  static const _bars = 16; // piste de 16 mesures, bouclée (gapless)
  Uint8List? _track;

  @override
  void initState() {
    super.initState();
    _track = clickTrackWav(bpm: _bpm.toDouble(), beatsPerBar: _beatsPerBar, bars: _bars);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  /// (Re)génère la piste de clics et recale la lecture au début de la mesure
  /// courante (si on joue) : le tempo change « direct », avec la latence de
  /// la régénération. Hors lecture, simple régénération pour le prochain start.
  Future<void> _regenTrack({bool resumeAtBar = false}) async {
    final wasPlaying = _playing;
    final pos = _player.position;
    final barMs = barIntervalMs(_bpm.toDouble(), _beatsPerBar);
    final bar = resumeAtBar && wasPlaying && barMs > 0
        ? (pos.inMilliseconds / barMs).floor()
        : 0;
    _track = clickTrackWav(
      bpm: _bpm.toDouble(),
      beatsPerBar: _beatsPerBar,
      bars: _bars,
    );
    await _player.setAudioSource(
      AudioSource.uri(Uri.dataFromBytes(_track!, mimeType: 'audio/wav')),
      initialPosition: Duration(milliseconds: (bar * barMs).round()),
    );
    await _player.setLoopMode(LoopMode.all); // boucle tip-top (gapless)
    if (wasPlaying) await _player.play();
  }

  void _onTempoChanged() {
    if (_playing) {
      unawaited(_regenTrack(resumeAtBar: true));
    } else {
      _track = clickTrackWav(bpm: _bpm.toDouble(), beatsPerBar: _beatsPerBar, bars: _bars);
    }
  }

  void _start() {
    unawaited(() async {
      await _regenTrack(resumeAtBar: false);
      await _player.play();
      _posSub?.cancel();
      _posSub = _player.positionStream.listen((pos) {
        final beatMs = beatIntervalMs(_bpm.toDouble());
        if (beatMs <= 0 || !mounted) return;
        setState(() {
          _playing = true;
          _currentBeat = (pos.inMilliseconds / beatMs).round();
        });
      });
      if (mounted) setState(() => _playing = true);
    }());
  }

  void _stop() {
    _posSub?.cancel();
    _posSub = null;
    unawaited(_player.stop());
    setState(() {
      _playing = false;
      _currentBeat = -1;
    });
  }

  void _tap() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _taps.add(now);
    if (_taps.length > 8) _taps.removeAt(0);
    final est = bpmFromTaps(_taps);
    if (est != null) setState(() => _bpm = est);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(leading: const MenuButton(), title: Text('🎵 ${l.metroTitle}')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Spacer(),
            Text('$_bpm', style: Theme.of(context).textTheme.displayLarge),
            Text(l.metroBpm, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            Slider(
              min: 30,
              max: 300,
              value: _bpm.toDouble(),
              onChanged: (v) { setState(() => _bpm = v.round()); _onTempoChanged(); },
            ),
            Row(
              children: [
                OutlinedButton(
                  onPressed: () { setState(() => _bpm = (_bpm - 1).clamp(30, 300)); _onTempoChanged(); },
                  child: const Text('−1'),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  child: TextField(
                    controller: TextEditingController(text: '$_bpm'),
                    key: ValueKey(_bpm),
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                    onSubmitted: (v) {
                      final n = int.tryParse(v);
                      if (n != null && n >= 30 && n <= 300) {
                        setState(() => _bpm = n);
                        _onTempoChanged();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () { setState(() => _bpm = (_bpm + 1).clamp(30, 300)); _onTempoChanged(); },
                  child: const Text('+1'),
                ),
                const Spacer(),
                DropdownButton<int>(
                  value: _beatsPerBar,
                  items: [2, 3, 4, 5, 6, 7, 8]
                      .map((n) => DropdownMenuItem(value: n, child: Text('$n/4')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _beatsPerBar = v);
                      _onTempoChanged();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_beatsPerBar, (i) {
                final active = _playing && _currentBeat % _beatsPerBar == i;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active
                        ? (i == 0 ? Colors.red : Theme.of(context).colorScheme.primary)
                        : Theme.of(context).colorScheme.outlineVariant,
                  ),
                );
              }),
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _playing ? _stop : _start,
                    style: FilledButton.styleFrom(
                      backgroundColor: _playing ? Colors.red : null,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: Text(_playing ? l.metroStop : l.metroStart),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _tap,
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    child: Text(l.metroTap),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
