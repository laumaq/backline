import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/score_synth.dart';
import '../../l10n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import 'scores_repository.dart';

const int pitchMin = 36; // do2
const int pitchMax = 84; // do6
const int beats = 64; // 16 mesures 4/4
const double cellW = 26;
const double cellH = 16;

/// Écran éditeur/lecteur de partition écrite (piano-roll).
class ScoreScreen extends StatefulWidget {
  final String? scoreId;
  final String? trackId;
  const ScoreScreen({super.key, this.scoreId, this.trackId});

  @override
  State<ScoreScreen> createState() => _ScoreScreenState();
}

class _ScoreScreenState extends State<ScoreScreen> {
  final _repo = ScoresRepository();
  String? _id;
  String _title = '';
  ScoreData _score = ScoreData();
  int _lane = 0;
  double _dur = 1;
  bool _busy = false;
  String? _error;
  final _player = AudioPlayer();
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _id = widget.scoreId;
    _load();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = _id;
    if (id == null) return;
    try {
      final rows = await _repo.fetch();
      final s = rows.firstWhere((s) => s.id == id);
      if (mounted) {
        setState(() {
          _title = s.title;
          _score = s.data;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  String _instrLabel(AppLocalizations l, String i) {
    switch (i) {
      case 'piano':
        return l.scoreInstrPiano;
      case 'guitar_clean':
        return l.scoreInstrGuitarClean;
      case 'guitar_drive':
        return l.scoreInstrGuitarDrive;
      case 'guitar_disto':
        return l.scoreInstrGuitarDisto;
      case 'bass':
        return l.scoreInstrBass;
      case 'drums':
        return l.scoreInstrDrums;
      default:
        return i;
    }
  }

  void _toggleNote(int beat, int pitch, bool add) {
    setState(() {
      final lanes = _score.lanes;
      if (_lane >= lanes.length) return;
      final cur = lanes[_lane];
      final i = cur.notes.indexWhere((n) => n.p == pitch && n.s == beat);
      if (i >= 0) {
        if (!add) cur.notes.removeAt(i);
      } else if (add) {
        cur.notes.add(ScoreNote(p: pitch, s: beat.toDouble(), d: _dur, v: 0.9));
        cur.notes.sort((a, b) => a.s.compareTo(b.s) == 0 ? a.p.compareTo(b.p) : a.s.compareTo(b.s));
      }
    });
  }

  Future<void> _play() async {
    await _stop();
    setState(() => _playing = true);
    try {
      final pcm = renderScore(_score);
      final wav = encodeWav(pcm, 44100);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/score_preview.wav');
      await file.writeAsBytes(wav, flush: true);
      await _player.setAudioSource(AudioSource.uri(Uri.file(file.path)));
      _player.playerStateStream.listen((s) {
        if (s.processingState == ProcessingState.completed && mounted) {
          setState(() => _playing = false);
        }
      });
      await _player.play();
    } catch (e) {
      if (mounted) {
        setState(() {
          _playing = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await _repo.upsert(
        id: _id,
        trackId: widget.trackId,
        title: _title.trim().isEmpty ? 'Sans titre' : _title.trim(),
        data: _score,
      );
      if (mounted) setState(() => _id = id);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final rows = pitchMax - pitchMin + 1;
    return Scaffold(
      appBar: AppBar(title: Text(l.scoreTitle)),
      body: Column(
        children: [
          // barre d'outils
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: TextEditingController(text: _title)..selection =
                        TextSelection.collapsed(offset: _title.length),
                    decoration: InputDecoration(
                      labelText: l.scoreTitlePh,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) => _title = v,
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: l.scoreTempo,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    controller: TextEditingController(text: '${_score.tempo}'),
                    onSubmitted: (v) => setState(() {
                      _score.tempo = (int.tryParse(v) ?? 120).clamp(30, 300);
                    }),
                  ),
                ),
                DropdownButton<double>(
                  value: _dur,
                  items: [0.5, 1.0, 2.0, 4.0]
                      .map((d) => DropdownMenuItem(
                          value: d, child: Text('$d ${l.scoreBeats}')))
                      .toList(),
                  onChanged: (v) => setState(() => _dur = v ?? 1),
                ),
                FilledButton.icon(
                  onPressed: _playing ? _stop : _play,
                  icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
                  label: Text(_playing ? l.scoreStop : l.scorePlay),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.save),
                  label: Text(l.scoreSave),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          // pistes
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < _score.lanes.length; i++)
                  ChoiceChip(
                    label: Text('${i + 1}. ${_instrLabel(l, _score.lanes[i].instrument)}'),
                    selected: i == _lane,
                    onSelected: (_) => setState(() => _lane = i),
                  ),
                if (_score.lanes.isNotEmpty) ...[
                  DropdownButton<String>(
                    value: _score.lanes[_lane].instrument,
                    items: instruments
                        .map((i) => DropdownMenuItem(
                            value: i, child: Text(_instrLabel(l, i))))
                        .toList(),
                    onChanged: (v) => setState(() {
                      if (v != null) _score.lanes[_lane].instrument = v;
                    }),
                  ),
                  IconButton(
                    tooltip: l.scoreDeleteLane,
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => setState(() {
                      _score.lanes.removeAt(_lane);
                      _lane = _lane.clamp(0, _score.lanes.length - 1);
                    }),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _score.lanes.add(ScoreLane(instrument: 'piano'));
                    _lane = _score.lanes.length - 1;
                  }),
                  icon: const Icon(Icons.add),
                  label: Text(l.scoreAddLane),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // piano-roll
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                child: SizedBox(
                  width: beats * cellW,
                  height: rows * cellH,
                  child: Listener(
                    onPointerDown: (e) => _cell(e.localPosition, true),
                    onPointerMove: (e) {
                      if (e.buttons == 0) return;
                      _cell(e.localPosition, true);
                    },
                    child: CustomPaint(
                      painter: _PianoRollPainter(_score, _lane, pitchMin, pitchMax),
                      size: Size(beats * cellW, rows * cellH),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _cell(Offset local, bool add) {
    final beat = (local.dx / cellW).floor().clamp(0, beats - 1);
    final pitch = pitchMax - (local.dy / cellH).floor().clamp(0, pitchMax - pitchMin);
    final cur = _lane < _score.lanes.length ? _score.lanes[_lane] : null;
    final exists = cur?.notes.any((n) => n.p == pitch && n.s == beat) ?? false;
    _toggleNote(beat, pitch, add && !exists);
  }
}

class _PianoRollPainter extends CustomPainter {
  final ScoreData score;
  final int lane;
  final int pitchMin;
  final int pitchMax;
  _PianoRollPainter(this.score, this.lane, this.pitchMin, this.pitchMax);

  @override
  void paint(Canvas canvas, Size size) {
    final rows = pitchMax - pitchMin + 1;
    // fond + grille
    for (var r = 0; r < rows; r++) {
      final pitch = pitchMax - r;
      final isBlack = [1, 3, 6, 8, 10].contains(pitch % 12);
      final paint = Paint()..color = isBlack ? const Color(0xFF1E1A16) : const Color(0xFF161310);
      canvas.drawRect(Rect.fromLTWH(0, r * cellH, size.width, cellH), paint);
    }
    final grid = Paint()
      ..color = const Color(0xFF282320)
      ..strokeWidth = 1;
    for (var b = 0; b <= beats; b++) {
      final strong = b % 4 == 0;
      final p = Paint()
        ..color = strong ? const Color(0xFF3B342C) : const Color(0xFF282320);
      canvas.drawLine(Offset(b * cellW, 0), Offset(b * cellW, size.height), p);
    }
    for (var r = 0; r <= rows; r++) {
      canvas.drawLine(Offset(0, r * cellH), Offset(size.width, r * cellH), grid);
    }
    // notes
    for (var li = 0; li < score.lanes.length; li++) {
      final active = li == lane;
      final paint = Paint()
        ..color = (active ? AppColors.primary : const Color(0xFF8A6A10))
            .withValues(alpha: active ? 0.95 : 0.45);
      for (final n in score.lanes[li].notes) {
        canvas.drawRect(
          Rect.fromLTWH(
            n.s * cellW + 1,
            (pitchMax - n.p) * cellH + 1,
            (n.d * cellW - 2).clamp(2, double.infinity),
            cellH - 2,
          ),
          paint,
        );
      }
    }
    // numéros de mesures
    final tp = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
            style: const TextStyle(color: Color(0xFF8A8177), fontSize: 10),
            text: ''));
    for (var m = 0; m < beats ~/ 4; m++) {
      tp.text = TextSpan(
          style: const TextStyle(color: Color(0xFF8A8177), fontSize: 10),
          text: '${m + 1}');
      tp.layout();
      tp.paint(canvas, Offset(m * 4 * cellW + 3, 2));
    }
  }

  @override
  bool shouldRepaint(covariant _PianoRollPainter old) =>
      old.score != score || old.lane != lane;
}
