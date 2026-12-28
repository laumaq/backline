import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/score_midi.dart';
import '../../core/score_notation.dart';
import '../../core/score_synth.dart';
import '../../l10n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import 'scores_repository.dart';

const double lineGap = 10;
const double staffH = lineGap * 4;
const double marginL = 46;
const double marginR = 12;
const double measureMinW = 90;
const double vm = 130; // marge verticale au-dessus/en-dessous des portées

const List<double> durations = [4, 2, 1, 0.5, 0.25];
const List<String> durationGlyphs = ['𝅝', '𝅗𝅥', '𝅘𝅥', '𝅘𝅥𝅮', '𝅘𝅥𝅯'];
const List<List<int>> timeSigs = [
  [4, 4], [3, 4], [2, 4], [6, 8], [3, 8],
];

// positions (steps) des altérations d'armure
const List<int> sharpPosTreble = [8, 5, 9, 6, 3, 7, 4];
const List<int> flatPosTreble = [4, 7, 3, 6, 2, 5, 1];
const List<int> sharpPosBass = [-6, -9, -5, -8, -11, -7, -10];
const List<int> flatPosBass = [-10, -7, -11, -8, -12, -9, -6];

double stepY(int step) => staffH - step * (lineGap / 2);

/// Écran éditeur/lecteur de partition écrite : notation classique (portées,
/// clé, armure, chiffrage, altérations), saisie directement sur la portée.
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
  Cursor _cursor = const Cursor(lane: 0, measure: 0, beat: 0);
  int _lane = 0;
  double _dur = 1;
  String? _acc;
  ({int lane, double s, int p})? _sel;
  ScoreNote? _clip;
  bool _tie = false;
  bool _slur = false;
  int? _tuplet;
  String? _dyn;
  double? _loopA;
  double? _loopB;
  final GlobalKey _paintKey = GlobalKey();
  bool _rest = false;
  bool _dot = false;
  bool _erase = false;
  double _zoom = 1.0;
  double? _playhead;
  final List<ScoreData> _undo = [];
  final List<ScoreData> _redo = [];
  bool _busy = false;
  String? _error;
  final _player = AudioPlayer();
  StreamSubscription? _posSub;
  StreamSubscription? _stateSub;
  bool _seeking = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _id = widget.scoreId;
    _load();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _stateSub?.cancel();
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

  void _commit(ScoreData next) {
    _undo.add(_score);
    if (_undo.length > 50) _undo.removeAt(0);
    _redo.clear();
    setState(() => _score = next);
  }

  void _undoFn() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(_score);
      _score = _undo.removeLast();
    });
  }

  void _redoFn() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(_score);
      _score = _redo.removeLast();
    });
  }

  String _instrLabel(AppLocalizations l, String i) {
    switch (i) {
      case 'piano': return l.scoreInstrPiano;
      case 'guitar_clean': return l.scoreInstrGuitarClean;
      case 'guitar_drive': return l.scoreInstrGuitarDrive;
      case 'guitar_disto': return l.scoreInstrGuitarDisto;
      case 'bass': return l.scoreInstrBass;
      case 'drums': return l.scoreInstrDrums;
      default: return i;
    }
  }

  Future<void> _exportMidi() async {
    try {
      final bytes = scoreToMidi(_score);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/partition_${DateTime.now().millisecondsSinceEpoch}.mid');
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)], text: 'Partition MIDI');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _exportPng() async {
    try {
      final boundary = _paintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image img = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/partition_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await Share.shareXFiles([XFile(file.path)], text: 'Partition');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _play() async {
    await _stop();
    setState(() => _playing = true);
    try {
      final pcm = renderScore(_score);
      final wav = encodeWav(pcm, 44100);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/score_preview_${DateTime.now().millisecondsSinceEpoch}.wav');
      await file.writeAsBytes(wav, flush: true);
      await _player.setAudioSource(AudioSource.uri(Uri.file(file.path)));
      final beatSec = 60 / _score.tempo;
      _posSub?.cancel();
      _posSub = _player.positionStream.listen((pos) async {
        if (!mounted || !_playing) return;
        var beat = pos.inMilliseconds / 1000 / beatSec;
        // boucle A-B : retour au point A quand on dépasse B
        if (_loopA != null && _loopB != null) {
          final a = math.min(_loopA!, _loopB!);
          final b = math.max(_loopA!, _loopB!);
          if (b > a && beat >= b && !_seeking) {
            _seeking = true;
            await _player.seek(Duration(milliseconds: (a * beatSec * 1000).round()));
            _seeking = false;
            beat = a;
          }
        }
        setState(() => _playhead = beat);
      });
      _stateSub?.cancel();
      _stateSub = _player.playerStateStream.listen((s) {
        if (s.processingState == ProcessingState.completed && mounted) {
          setState(() {
            _playing = false;
            _playhead = null;
          });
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
    if (mounted) setState(() {
      _playing = false;
      _playhead = null;
    });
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

  void _onTap(Offset local, double width) {
    final local0 = local / _zoom;
    final y = local0.dy - vm;
    final n = layoutScore(_score);
    final lanes = n.lanes.length;
    final sysW0 = width - marginL - marginR;
    final perRowAll = _score.perRow > 0 ? _score.perRow : math.max(1, (sysW0 / measureMinW).floor()).toInt();
    final rowsAll = math.max(1, (measureCount(_score) / perRowAll).ceil()).toInt();
    final lane = (lanes == 0 ? 0 : ((y - 12) / (rowsAll * (staffH + 18))).floor()).clamp(0, lanes - 1);
    final laneTop = 12 + lane * rowsAll * (staffH + 18);
    final row = math.max(0, ((y - laneTop) / (staffH + 18)).floor());
    final rowTop = laneTop + row * (staffH + 18);
    // autorise le clic au-dessus/dessous de la portée (lignes supplémentaires)
    final step = (((staffH - (y - rowTop)) / (lineGap / 2)).round()).clamp(-26, 34);
    final bpm = beatsPerMeasure(n.timeSig);
    final sysWidth = width - marginL - marginR;
    final perRow = _score.perRow > 0 ? _score.perRow : math.max(1, (sysWidth / measureMinW).floor()).toInt();
    final measureW = sysWidth / perRow;
    final measures = measureCount(_score);
    final rows = math.max(1, (measures / perRow).ceil()).toInt();
    if (row >= rows) return;
    final m0 = row * perRow;
    final mi = ((local0.dx - marginL) / measureW).floor().clamp(0, perRow - 1).toInt();
    final measure = m0 + mi;
    // zone réservée de la 1re mesure (clé + armure + chiffrage) : pas de note ici
    final pad = (lane == 0 && row == 0 && mi == 0) ? firstMeasurePad.toDouble() : 8.0;
    if (lane == 0 && row == 0 && mi == 0 && local0.dx < marginL + firstMeasurePad) return;
    final beatRaw = ((local0.dx - marginL - mi * measureW - pad) / math.max(20.0, measureW - pad - 8)) * bpm;
    // aimantage sur la grille de la durée choisie (4 noires -> temps 0,1,2,3)
    final beat = snapBeat(beatRaw, _dur, bpm, dot: _dot);
    final cur = Cursor(lane: lane, measure: measure, beat: beat);
    // note proche du clic (tolérance) -> sélection, sinon insertion
    final hit = hitNote(_score, lane, measure, beatRaw, step, _dur, dot: _dot);
    if (_erase && hit != null) {
      setState(() {
        _sel = null;
        _commit(removeNote(_score, lane, hit.s, hit.p));
      });
      return;
    }
    setState(() {
      if (hit != null) {
        // clic sur une note existante -> sélection (re-clic = désélection)
        if (_sel != null && _sel!.lane == lane && (_sel!.s - hit.s).abs() < 1e-6 && _sel!.p == hit.p) {
          _sel = null;
        } else {
          _sel = (lane: lane, s: hit.s, p: hit.p);
        }
        return;
      }
      _sel = null;
      final prev = _score;
      final r = insertNoteAt(_score, cur, step, _dur, _rest ? null : _acc, rest: _rest, dot: _dot, tie: _tie, slur: _slur, tuplet: _tuplet, dyn: _dyn);
      _undo.add(prev);
      if (_undo.length > 50) _undo.removeAt(0);
      _redo.clear();
      _score = r.score;
      _cursor = r.cursor;
      _lane = lane;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final width = MediaQuery.of(context).size.width - 32;
    return Scaffold(
      appBar: AppBar(title: Text(l.scoreTitle)),
      body: Column(
        children: [
          // barre d'outils
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 6,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: TextEditingController(text: _title),
                    decoration: InputDecoration(
                      labelText: l.scoreTitlePh,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) => _title = v,
                  ),
                ),
                SizedBox(
                  width: 100,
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
                for (var i = 0; i < durations.length; i++)
                  ChoiceChip(
                    label: Text(durationGlyphs[i], style: const TextStyle(fontSize: 18)),
                    selected: _dur == durations[i],
                    onSelected: (_) => setState(() {
                      if (_sel != null) {
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, d: durations[i]));
                      } else {
                        _dur = durations[i];
                      }
                    }),
                  ),
                for (final a in ['sharp', 'flat', 'natural'])
                  ChoiceChip(
                    label: Text(a == 'sharp' ? '♯' : a == 'flat' ? '♭' : '♮'),
                    selected: _acc == a,
                    onSelected: (_) => setState(() {
                      final v = _acc == a ? null : a;
                      if (_sel != null) {
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, acc: v));
                      } else {
                        _acc = v;
                      }
                    }),
                  ),
                ChoiceChip(
                  label: const Text('𝄽'),
                  selected: _rest,
                  onSelected: (_) => setState(() => _rest = !_rest),
                ),
                ChoiceChip(
                  label: const Text('·'),
                  selected: _dot,
                  onSelected: (_) => setState(() => _dot = !_dot),
                ),
                ChoiceChip(
                  label: const Text('🧽'),
                  selected: _erase,
                  onSelected: (_) => setState(() => _erase = !_erase),
                ),
                Tooltip(
                  message: 'Liaison de prolongation (tie)',
                  child: ChoiceChip(
                    label: const Text('⌒'),
                    selected: _tie,
                    onSelected: (_) => setState(() {
                      if (_sel != null) {
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, tie: !_tie));
                      }
                      _tie = !_tie;
                    }),
                  ),
                ),
                Tooltip(
                  message: "Liaison d'expression (slur)",
                  child: ChoiceChip(
                    label: const Text('∪'),
                    selected: _slur,
                    onSelected: (_) => setState(() {
                      if (_sel != null) {
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, slur: !_slur));
                      }
                      _slur = !_slur;
                    }),
                  ),
                ),
                Tooltip(
                  message: 'N-olet : 3=triolet, 5=quintolet, 6, 7 (sinon aucun)',
                  child: ChoiceChip(
                    label: Text(_tuplet == null ? '3' : '$_tuplet'),
                    selected: _tuplet != null,
                    onSelected: (_) => setState(() {
                      const cycle = [null, 3, 5, 6, 7];
                      final v = cycle[(cycle.indexOf(_tuplet) + 1) % cycle.length];
                      if (_sel != null) {
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p,
                            tuplet: v, clearTuplet: v == null));
                      }
                      _tuplet = v;
                    }),
                  ),
                ),
                Tooltip(
                  message: 'Nuance ppp..fff',
                  child: DropdownButton<String>(
                    value: _dyn ?? '',
                    items: ['', 'ppp', 'pp', 'p', 'mp', 'mf', 'f', 'ff', 'fff']
                        .map((d) => DropdownMenuItem(value: d, child: Text(d.isEmpty ? 'dyn' : d)))
                        .toList(),
                    onChanged: (v) {
                      setState(() {
                        final nv = (v == null || v.isEmpty) ? null : v;
                        if (_sel != null) {
                          _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p,
                              dyn: nv, clearDyn: nv == null));
                        }
                        _dyn = nv;
                      });
                    },
                  ),
                ),
                Tooltip(message: 'Annuler', child: IconButton(onPressed: _undo.isEmpty ? null : _undoFn, icon: const Icon(Icons.undo))),
                Tooltip(message: 'Rétablir', child: IconButton(onPressed: _redo.isEmpty ? null : _redoFn, icon: const Icon(Icons.redo))),
                Tooltip(message: 'Zoom arrière', child: IconButton(
                  onPressed: () => setState(() => _zoom = math.max(0.6, (_zoom - 0.2).roundToDouble() / 1)),
                  icon: const Icon(Icons.zoom_out),
                )),
                Text('${(_zoom * 100).round()}%'),
                Tooltip(message: 'Zoom avant', child: IconButton(
                  onPressed: () => setState(() => _zoom = math.min(2.0, _zoom + 0.2)),
                  icon: const Icon(Icons.zoom_in),
                )),
                Tooltip(
                  message: 'Trou : avancer le curseur d\'une durée (Tab)',
                  child: IconButton(
                    icon: const Icon(Icons.skip_next),
                    onPressed: () => setState(() {
                      final bpm = beatsPerMeasure(_score.timeSig);
                      var beat = _cursor.beat + _dur * (_dot ? 1.5 : 1);
                      var measure = _cursor.measure;
                      while (beat >= bpm - 1e-9) {
                        beat -= bpm;
                        measure += 1;
                      }
                      _cursor = Cursor(lane: _cursor.lane, measure: measure, beat: beat);
                    }),
                  ),
                ),
                if (_sel != null)
                  Tooltip(
                    message: 'Copier la note (Ctrl+C)',
                    child: IconButton(
                      icon: const Icon(Icons.copy),
                      onPressed: () => setState(() {
                        _clip = _score.lanes[_sel!.lane].notes.firstWhere(
                            (n) => (n.s - _sel!.s).abs() < 1e-6 && n.p == _sel!.p);
                      }),
                    ),
                  ),
                if (_clip != null)
                  Tooltip(
                    message: 'Coller au curseur (Ctrl+V)',
                    child: IconButton(
                      icon: const Icon(Icons.paste),
                      onPressed: () => setState(() {
                        final r = pasteNoteAt(_score, _cursor, _clip!);
                        _commit(r.score);
                        _cursor = r.cursor;
                        _sel = null;
                      }),
                    ),
                  ),
                if (_sel != null)
                  Tooltip(
                    message: 'Dupliquer la note juste après (Ctrl+D)',
                    child: IconButton(
                      icon: const Icon(Icons.content_copy),
                      onPressed: () => setState(() {
                        final n = _score.lanes[_sel!.lane].notes.firstWhere(
                            (x) => (x.s - _sel!.s).abs() < 1e-6 && x.p == _sel!.p);
                        final bpm = beatsPerMeasure(_score.timeSig);
                        final sAbs = _sel!.s + effectiveBeats(n);
                        final r = pasteNoteAt(_score, Cursor(lane: _sel!.lane, measure: (sAbs / bpm).floor(), beat: sAbs % bpm), n);
                        _commit(r.score);
                      }),
                    ),
                  ),
                if (_sel != null) ...[
                  Tooltip(
                    message: 'Monter la note (degré +1)',
                    child: IconButton(
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: () => setState(() {
                        final step = pitchToStep(_sel!.p, _score.keySig) + 1;
                        final np = stepToPitch(step, _score.keySig);
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, pNew: np));
                        _sel = (lane: _sel!.lane, s: _sel!.s, p: np);
                      }),
                    ),
                  ),
                  Tooltip(
                    message: 'Descendre la note (degré -1)',
                    child: IconButton(
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: () => setState(() {
                        final step = pitchToStep(_sel!.p, _score.keySig) - 1;
                        final np = stepToPitch(step, _score.keySig);
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, pNew: np));
                        _sel = (lane: _sel!.lane, s: _sel!.s, p: np);
                      }),
                    ),
                  ),
                  Tooltip(
                    message: 'Durée plus courte',
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => setState(() {
                        final note = _score.lanes[_sel!.lane].notes.firstWhere(
                            (n) => (n.s - _sel!.s).abs() < 1e-6 && n.p == _sel!.p);
                        final idx = durations.indexOf(note.d);
                        final next = (idx + 1).clamp(0, durations.length - 1);
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, d: durations[next]));
                      }),
                    ),
                  ),
                  Tooltip(
                    message: 'Durée plus longue',
                    child: IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: () => setState(() {
                        final note = _score.lanes[_sel!.lane].notes.firstWhere(
                            (n) => (n.s - _sel!.s).abs() < 1e-6 && n.p == _sel!.p);
                        final idx = durations.indexOf(note.d);
                        final next = (idx - 1).clamp(0, durations.length - 1);
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, d: durations[next]));
                      }),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _commit(removeNote(_score, _sel!.lane, _sel!.s, _sel!.p));
                      _sel = null;
                    }),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: Text(l.scoreDeleteNote),
                  ),
                ],
                ChoiceChip(
                  label: Text(l.scoreAccNone),
                  selected: _acc == null,
                  onSelected: (_) => setState(() {
                    if (_sel != null) {
                      _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, clearAcc: true));
                    }
                    _acc = null;
                  }),
                ),
                DropdownButton<String>(
                  value: _score.clef,
                  items: [
                    DropdownMenuItem(value: 'treble', child: Text(l.scoreClefTreble)),
                    DropdownMenuItem(value: 'bass', child: Text(l.scoreClefBass)),
                  ],
                  onChanged: (v) => setState(() => _score.clef = v ?? 'treble'),
                ),
                DropdownButton<int>(
                  value: _score.keySig,
                  items: List.generate(15, (i) => i - 7)
                      .map((k) => DropdownMenuItem(
                          value: k,
                          child: Text(k > 0 ? '$k♯' : k < 0 ? '${-k}♭' : l.scoreKeyNone)))
                      .toList(),
                  onChanged: (v) => setState(() => _score.keySig = v ?? 0),
                ),
                DropdownButton<String>(
                  value: '${_score.timeSig[0]}/${_score.timeSig[1]}',
                  items: timeSigs
                      .map((ts) => DropdownMenuItem(
                          value: '${ts[0]}/${ts[1]}', child: Text('${ts[0]}/${ts[1]}')))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final parts = v.split('/').map(int.parse).toList();
                    setState(() => _score.timeSig = parts);
                  },
                ),
                // mesures par ligne
                Tooltip(
                  message: 'Mesures par ligne',
                  child: DropdownButton<int>(
                    value: _score.perRow,
                    items: [0, 2, 3, 4, 6, 8]
                        .map((n) => DropdownMenuItem(value: n, child: Text(n == 0 ? 'auto' : '$n')))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _score.perRow = v);
                    },
                  ),
                ),
                // boucle A/B au curseur
                Tooltip(
                  message: 'Début boucle A (curseur)',
                  child: OutlinedButton(
                    onPressed: () => setState(() => _loopA = _cursor.measure * beatsPerMeasure(_score.timeSig) + _cursor.beat),
                    style: _loopA != null ? OutlinedButton.styleFrom(backgroundColor: AppColors.primary.withValues(alpha: 0.25)) : null,
                    child: const Text('A'),
                  ),
                ),
                Tooltip(
                  message: 'Fin boucle B (curseur)',
                  child: OutlinedButton(
                    onPressed: () => setState(() => _loopB = _cursor.measure * beatsPerMeasure(_score.timeSig) + _cursor.beat),
                    style: _loopB != null ? OutlinedButton.styleFrom(backgroundColor: AppColors.primary.withValues(alpha: 0.25)) : null,
                    child: const Text('B'),
                  ),
                ),
                if (_loopA != null || _loopB != null)
                  Tooltip(
                    message: 'Effacer la boucle',
                    child: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() {
                        _loopA = null;
                        _loopB = null;
                      }),
                    ),
                  ),
                // champ parole quand une note est sélectionnée
                if (_sel != null)
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: TextEditingController(
                        text: _score.lanes[_sel!.lane].notes
                            .firstWhere((n) => (n.s - _sel!.s).abs() < 1e-6 && n.p == _sel!.p)
                            .lyric ?? '',
                      )..selection = const TextSelection.collapsed(offset: 0),
                      decoration: const InputDecoration(labelText: 'Parole', isDense: true),
                      onSubmitted: (v) => setState(() {
                        _commit(updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, lyric: v.isEmpty ? null : v, clearLyric: v.isEmpty));
                      }),
                    ),
                  ),
                // exports
                Tooltip(
                  message: 'Exporter en MIDI (.mid)',
                  child: IconButton(icon: const Icon(Icons.music_note), onPressed: _exportMidi),
                ),
                Tooltip(
                  message: 'Exporter en PNG',
                  child: IconButton(icon: const Icon(Icons.image_outlined), onPressed: _exportPng),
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
                    onSelected: (_) => setState(() {
                      _lane = i;
                      _cursor = Cursor(lane: i, measure: 0, beat: 0);
                    }),
                  ),
                if (_score.lanes.isNotEmpty) ...[
                  DropdownButton<String>(
                    value: _score.lanes[_lane].instrument,
                    items: instruments
                        .map((i) => DropdownMenuItem(value: i, child: Text(_instrLabel(l, i))))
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
                    _cursor = Cursor(lane: _lane, measure: 0, beat: 0);
                  }),
                  icon: const Icon(Icons.add),
                  label: Text(l.scoreAddLane),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // portée interactive
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                child: Listener(
                  onPointerDown: (e) => _onTap(e.localPosition, width),
                  child: RepaintBoundary(
                    key: _paintKey,
                    child: CustomPaint(
                      painter: _StaffPainter(_score, _cursor, width, _sel, _playhead, _zoom),
                      size: Size(width * _zoom, _staffHeight(width) * _zoom),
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

  double _staffHeight(double width) {
    final sysWidth = width - marginL - marginR;
    final perRow = _score.perRow > 0 ? _score.perRow : math.max(1, (sysWidth / measureMinW).floor()).toInt();
    final rows = math.max(1, (measureCount(_score) / perRow).ceil()).toInt();

    return math.max(1, layoutScore(_score).lanes.length) * rows * (staffH + 18) + 24 + 2 * vm;
  }
}

class _StaffPainter extends CustomPainter {
  final ScoreData score;
  final Cursor cursor;
  final ({int lane, double s, int p})? sel;
  final double? playhead;
  final double width;
  final double zoom;
  _StaffPainter(this.score, this.cursor, this.width, this.sel, this.playhead, this.zoom);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(zoom);
    canvas.translate(0, vm);
    final n = layoutScore(score);
    final measures = measureCount(score);
    final sysWidth = width - marginL - marginR;
    final perRow = score.perRow > 0 ? score.perRow : math.max(1, (sysWidth / measureMinW).floor()).toInt();
    final measureW = sysWidth / perRow;
    final rows = math.max(1, (measures / perRow).ceil()).toInt();
    final bpm = beatsPerMeasure(n.timeSig);
    final treble = n.clef == 'treble';
    final accPos = treble
        ? (n.keySig > 0 ? sharpPosTreble : flatPosTreble)
        : (n.keySig > 0 ? sharpPosBass : flatPosBass);
    final accGlyph = n.keySig > 0 ? '♯' : '♭';
    final accCount = n.keySig.abs();

    final linePaint = Paint()..color = const Color(0xFFCFC6B8);
    final notePaint = Paint()..color = AppColors.primary;

    void txt(String s, double x, double y, double size, {bool bold = false}) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: const Color(0xFFCFC6B8),
            fontSize: size,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x, y));
    }

    for (var li = 0; li < n.lanes.length; li++) {
      final lane = n.lanes[li];
      for (var row = 0; row < rows; row++) {
        final rowTop = 12 + li * rows * (staffH + 18) + row * (staffH + 18);
        final m0 = row * perRow;
        final count = (measures - m0).clamp(0, perRow).toInt();
        if (count == 0) continue;
        final x0 = marginL;
        final lines = lane.percu ? [lineGap * 2] : [0.0, lineGap, lineGap * 2, lineGap * 3, lineGap * 4];
        for (final l in lines) {
          canvas.drawLine(Offset(x0, rowTop + l), Offset(x0 + count * measureW, rowTop + l), linePaint);
        }
        if (!lane.percu) {
          txt(treble ? '𝄞' : '𝄢', x0 - 34, rowTop + staffH + 4, staffH + 6);
          for (var i = 0; i < accCount; i++) {
            txt(accGlyph, x0 - 26 + i * 11, rowTop + stepY(accPos[i]) - 11, 16);
          }
          if (li == 0 && row == 0) {
            txt('${n.timeSig[0]}', x0 + 26, rowTop + lineGap * 1.6 - 2, 16, bold: true);
            txt('${n.timeSig[1]}', x0 + 26, rowTop + lineGap * 3.4 - 2, 16, bold: true);
          }
        } else {
          // clé percussion
          canvas.drawRect(Rect.fromLTWH(x0 - 33, rowTop + lineGap * 1.4, 8, lineGap * 1.2),
              Paint()..style = PaintingStyle.stroke..color = const Color(0xFFCFC6B8));
          canvas.drawLine(Offset(x0 - 28, rowTop + lineGap * 1.2), Offset(x0 - 28, rowTop + lineGap * 2.8), linePaint);
        }
        for (var mi = 0; mi < count; mi++) {
          final mx = x0 + mi * measureW;
          canvas.drawLine(Offset(mx, rowTop), Offset(mx, rowTop + staffH), linePaint);
          if (mi == 0) txt('${m0 + mi + 1}', mx + 3, rowTop - 12, 9);
          final m = lane.measures[m0 + mi];
          final pad = (li == 0 && row == 0 && mi == 0) ? firstMeasurePad.toDouble() : 8.0;
          final positions = m.notes
              .map((note) => (note: note, x: mx + pad + (note.beat / m.beats) * (measureW - pad - 8)))
              .toList();
          // beams
          final flagged = positions.where((p) => !p.note.rest && p.note.flags >= 1).toList();
          final beamed = <NotationNote>{};
          for (final up in [true, false]) {
            final g = flagged.where((p) => (p.note.step < 4) == up).toList();
            if (g.length >= 2) {
              for (final p in g) {
                beamed.add(p.note);
              }
              final isUp = up;
              final sx = (double x) => isUp ? x + 4.4 : x - 4.4;
              final sy = (NotationNote nn) =>
                  rowTop + stepY(nn.step) + (isUp ? -1 - lineGap * 3.5 : 1 + lineGap * 3.5);
              final beamPaint = Paint()
                ..color = const Color(0xFFCFC6B8)
                ..strokeWidth = 4;
              canvas.drawLine(Offset(sx(g.first.x), sy(g.first.note)), Offset(sx(g.last.x), sy(g.last.note)), beamPaint);
              if (g.any((p) => p.note.flags >= 2)) {
                canvas.drawLine(
                    Offset(sx(g.first.x), sy(g.first.note) + (isUp ? 6 : -6)),
                    Offset(sx(g.last.x), sy(g.last.note) + (isUp ? 6 : -6)),
                    Paint()
                      ..color = const Color(0xFFCFC6B8)
                      ..strokeWidth = 3);
              }
            }
          }
          for (final p in positions) {
            _drawNote(canvas, p.x, rowTop, p.note, notePaint, linePaint, lane.percu, beamed.contains(p.note), txt);
            if (p.note.lyric != null && p.note.lyric!.isNotEmpty) {
              txt(p.note.lyric!, p.x - 8, rowTop + staffH + 16, 11);
            }
            if (p.note.dyn != null && p.note.dyn!.isNotEmpty) {
              txt(p.note.dyn!, p.x - 6, rowTop + staffH + (p.note.lyric != null ? 30 : 16), 13);
            }
          }
          // liaisons (tie/slur) + n-olets
          final sorted = [...positions]
            ..sort((a, b) => a.note.beat != b.note.beat
                ? a.note.beat.compareTo(b.note.beat)
                : a.note.step.compareTo(b.note.step));
          for (var i = 0; i < sorted.length; i++) {
            final note = sorted[i].note;
            if (!note.tie && !note.slur) continue;
            if (i + 1 >= sorted.length) continue;
            final next = sorted[i + 1];
            final x1 = sorted[i].x + 5, y1 = rowTop + stepY(note.step) + (note.step >= 4 ? -7 : 7);
            final x2 = next.x - 5, y2 = rowTop + stepY(next.note.step) + (next.note.step >= 4 ? -7 : 7);
            final lift = note.slur ? 18.0 : 10.0;
            final my = note.step >= 4 ? math.min(y1, y2) - lift : math.max(y1, y2) + lift;
            final arc = Paint()..color = const Color(0xFFCFC6B8)..strokeWidth = 1.2;
            final path = Path()
              ..moveTo(x1, y1)
              ..quadraticBezierTo((x1 + x2) / 2, my, x2, y2);
            canvas.drawPath(path, arc);
          }
          var ti = 0;
          while (ti < sorted.length) {
            final t = sorted[ti].note.tuplet;
            if (t == null || sorted[ti].note.rest) { ti++; continue; }
            var tj = ti;
            while (tj + 1 < sorted.length && sorted[tj + 1].note.tuplet == t && !sorted[tj + 1].note.rest) tj++;
            if (tj > ti) {
              final x1 = sorted[ti].x - 4, x2 = sorted[tj].x + 4;
              final yTop = rowTop - 6.0;
              final arc = Paint()..color = const Color(0xFFCFC6B8)..strokeWidth = 1.2;
              final path = Path()
                ..moveTo(x1, yTop)
                ..quadraticBezierTo((x1 + x2) / 2, yTop - 12, x2, yTop);
              canvas.drawPath(path, arc);
              txt('$t', (x1 + x2) / 2 - 3, yTop - 6, 11);
            }
            ti = tj + 1;
          }
        }
        final xEnd = x0 + count * measureW;
        canvas.drawLine(Offset(xEnd - 4, rowTop), Offset(xEnd - 4, rowTop + staffH),
            Paint()..color = const Color(0xFFCFC6B8)..strokeWidth = 3);
        canvas.drawLine(Offset(xEnd, rowTop), Offset(xEnd, rowTop + staffH), linePaint);
      }
    }

    // note sélectionnée (contour rouge)
    final selNote = sel;
    if (selNote != null) {
      final measure = (selNote.s / bpm).floor();
      final row = measure ~/ perRow;
      final mi = measure % perRow;
      final lane = n.lanes[selNote.lane];
      final notes = lane.measures[measure].notes;
      final matches = notes.where((nn) => !nn.rest && stepToPitch(nn.step, n.keySig) == selNote.p).toList();
      final note = matches.isEmpty ? null : matches.first;
      if (note != null) {
        final mx = marginL + mi * measureW;
        final rowTop = 12 + selNote.lane * rows * (staffH + 18) + row * (staffH + 18);
        final pad = (selNote.lane == 0 && row == 0 && mi == 0) ? firstMeasurePad.toDouble() : 8.0;
        final x = mx + pad + (note.beat / bpm) * (measureW - pad - 8);
        canvas.drawOval(
            Rect.fromCenter(center: Offset(x, rowTop + stepY(note.step)), width: 16, height: 13),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = const Color(0xFFFF5544)
              ..strokeWidth = 2);
      }
    }

    // curseur d'insertion (ligne ambre)
    if (cursor.lane < n.lanes.length) {
      final row = cursor.measure ~/ perRow;
      final mi = cursor.measure % perRow;
      final pad = (cursor.measure == 0 && mi == 0) ? firstMeasurePad.toDouble() : 8.0;
      final cx = marginL + mi * measureW + pad + (cursor.beat / bpm) * (measureW - pad - 8);
      final cy = 12 + cursor.lane * rows * (staffH + 18) + row * (staffH + 18);
      canvas.drawLine(Offset(cx, cy - 6), Offset(cx, cy + staffH + 6),
          Paint()..color = AppColors.primary..strokeWidth = 2);
    }

    // playhead (lecture)
    if (playhead != null) {
      final measure = (playhead! / bpm).floor();
      final beat = playhead! - measure * bpm;
      final row = measure ~/ perRow;
      final mi = measure % perRow;
      final pad = (measure == 0 && mi == 0) ? firstMeasurePad.toDouble() : 8.0;
      final cx = marginL + mi * measureW + pad + (beat / bpm) * (measureW - pad - 8);
      for (var li = 0; li < n.lanes.length; li++) {
        final cy = 12 + li * rows * (staffH + 18) + row * (staffH + 18);
        canvas.drawLine(Offset(cx, cy - 6), Offset(cx, cy + staffH + 6),
            Paint()..color = AppColors.primary.withValues(alpha: 0.55)..strokeWidth = 1.5);
      }
    }
  }

  void _drawNote(
    Canvas canvas,
    double x,
    double rowTop,
    NotationNote note,
    Paint notePaint,
    Paint linePaint,
    bool percu,
    bool beamed,
    void Function(String, double, double, double, {bool bold}) txt,
  ) {
    final y = rowTop + stepY(note.step);
    if (note.rest) {
      _drawRest(canvas, x, rowTop, note.dur);
      return;
    }
    if (note.acc != null) {
      txt(note.acc == 'sharp' ? '♯' : note.acc == 'flat' ? '♭' : '♮', x - 10, y - 6, 14);
    }
    if (!percu) {
      for (var st = -2; st >= note.step; st -= 2) {
        canvas.drawLine(Offset(x - 7, rowTop + stepY(st)), Offset(x + 7, rowTop + stepY(st)), linePaint);
      }
      for (var st = 10; st <= note.step; st += 2) {
        canvas.drawLine(Offset(x - 7, rowTop + stepY(st)), Offset(x + 7, rowTop + stepY(st)), linePaint);
      }
    }
    if (percu) {
      final xp = Paint()
        ..color = AppColors.primary
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(x - 4.5, y - 3.5), Offset(x + 4.5, y + 3.5), xp);
      canvas.drawLine(Offset(x + 4.5, y - 3.5), Offset(x - 4.5, y + 3.5), xp);
    } else {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 9.2, height: 6.8), notePaint);
      if (note.hollow) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 9.2, height: 6.8),
            Paint()..color = const Color(0xFF161310));
        canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 9.2, height: 6.8),
            Paint()..style = PaintingStyle.stroke..color = const Color(0xFFCFC6B8)..strokeWidth = 1.6);
      }
    }
    if (note.dot) {
      canvas.drawCircle(Offset(x + 8, y), 1.6, notePaint);
    }
    final up = note.step < 4;
    final stemPaint = Paint()..color = const Color(0xFFCFC6B8);
    if (up) {
      canvas.drawLine(Offset(x + 4.4, y - 1), Offset(x + 4.4, y - lineGap * 3.5), stemPaint);
    } else {
      canvas.drawLine(Offset(x - 4.4, y + 1), Offset(x - 4.4, y + lineGap * 3.5), stemPaint);
    }
    if (!beamed && note.flags > 0) {
      final fp = Paint()..color = const Color(0xFFCFC6B8);
      for (var f = 0; f < note.flags; f++) {
        final fy = up ? y - lineGap * 3.5 + f * 6 : y + lineGap * 3.5 - f * 6;
        final path = Path()
          ..moveTo(up ? x + 4.4 : x - 4.4, fy)
          ..quadraticBezierTo(up ? x + 12 : x - 12, fy + (up ? 3 : -3), up ? x + 8 : x - 8, fy + (up ? 9 : -9))
          ..quadraticBezierTo(up ? x + 6 : x - 6, fy + (up ? 5 : -5), up ? x + 4.4 : x - 4.4, fy + (up ? 2 : -2))
          ..close();
        canvas.drawPath(path, fp);
      }
    }
  }

  void _drawRest(Canvas canvas, double x, double rowTop, double dur) {
    final p = Paint()..color = const Color(0xFFCFC6B8);
    if (dur >= 4) {
      canvas.drawRect(Rect.fromLTWH(x - 5, rowTop + stepY(6) + 1, 10, 4), p);
    } else if (dur >= 2) {
      canvas.drawRect(Rect.fromLTWH(x - 5, rowTop + stepY(4) - 4, 10, 4), p);
    } else if (dur >= 0.5) {
      final sp = Paint()
        ..color = const Color(0xFFCFC6B8)
        ..strokeWidth = 1.6;
      final path = Path()
        ..moveTo(x + 2, rowTop + stepY(10))
        ..lineTo(x - 3, rowTop + stepY(7))
        ..lineTo(x + 4, rowTop + stepY(4))
        ..lineTo(x - 2, rowTop + stepY(1));
      canvas.drawPath(path, sp);
    } else {
      final sp = Paint()
        ..color = const Color(0xFFCFC6B8)
        ..strokeWidth = 1.6;
      final path = Path()
        ..moveTo(x - 3, rowTop + stepY(9))
        ..lineTo(x + 3, rowTop + stepY(5))
        ..moveTo(x - 3, rowTop + stepY(5))
        ..lineTo(x + 3, rowTop + stepY(1));
      canvas.drawPath(path, sp);
      canvas.drawCircle(Offset(x + 5, rowTop + stepY(7)), 1.5, p);
    }
  }

  @override
  bool shouldRepaint(covariant _StaffPainter old) => true;
}
