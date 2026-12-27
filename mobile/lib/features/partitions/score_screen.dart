import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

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
      case 'piano': return l.scoreInstrPiano;
      case 'guitar_clean': return l.scoreInstrGuitarClean;
      case 'guitar_drive': return l.scoreInstrGuitarDrive;
      case 'guitar_disto': return l.scoreInstrGuitarDisto;
      case 'bass': return l.scoreInstrBass;
      case 'drums': return l.scoreInstrDrums;
      default: return i;
    }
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

  void _onTap(Offset local, double width) {
    final n = layoutScore(_score);
    final lanes = n.lanes.length;
    final lane = (lanes == 0 ? 0 : ((local.dy - 12) / (staffH + 34)).floor()).clamp(0, lanes - 1);
    final laneTop = 12 + lane * (staffH + 34);
    final row = math.max(0, ((local.dy - laneTop) / (staffH + 18)).floor());
    final rowTop = laneTop + row * (staffH + 18);
    // autorise le clic au-dessus/dessous de la portée (lignes supplémentaires)
    final step = (((staffH - (local.dy - rowTop)) / (lineGap / 2)).round()).clamp(-12, 20);
    final bpm = beatsPerMeasure(n.timeSig);
    final sysWidth = width - marginL - marginR;
    final perRow = math.max(1, (sysWidth / measureMinW).floor());
    final measureW = sysWidth / perRow;
    final measures = measureCount(_score);
    final rows = math.max(1, (measures / perRow).ceil());
    if (row >= rows) return;
    final m0 = row * perRow;
    final mi = ((local.dx - marginL) / measureW).floor().clamp(0, perRow - 1);
    final measure = m0 + mi;
    final beatRaw = ((local.dx - marginL - mi * measureW - 8) / math.max(20.0, measureW - 16)) * bpm;
    final beat = math.max(0.0, math.min(bpm, (beatRaw * 4).round() / 4));
    final cur = Cursor(lane: lane, measure: measure, beat: beat);
    final hit = noteAt(_score, cur, step);
    final sAbs = measure * beatsPerMeasure(layoutScore(_score).timeSig) + beat;
    setState(() {
      if (hit != null) {
        // clic sur une note existante -> sélection (再点一次 = désélection)
        if (_sel != null && _sel!.lane == lane && (_sel!.s - sAbs).abs() < 1e-6 && _sel!.p == hit.p) {
          _sel = null;
        } else {
          _sel = (lane: lane, s: sAbs, p: hit.p);
        }
        return;
      }
      _sel = null;
      final r = insertNoteAt(_score, cur, step, _dur, _acc);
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
                        _score = updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, d: durations[i]);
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
                        _score = updateNote(_score, _sel!.lane, _sel!.s, _sel!.p, acc: v);
                      } else {
                        _acc = v;
                      }
                    }),
                  ),
                if (_sel != null)
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _score = removeNote(_score, _sel!.lane, _sel!.s, _sel!.p);
                      _sel = null;
                    }),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: Text(l.scoreDeleteNote),
                  ),
                ChoiceChip(
                  label: Text(l.scoreAccNone),
                  selected: _acc == null,
                  onSelected: (_) => setState(() => _acc = null),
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
                  child: CustomPaint(
                    painter: _StaffPainter(_score, _cursor, width, _sel),
                    size: Size(width, _staffHeight(width)),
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
    final perRow = math.max(1, (sysWidth / measureMinW).floor());
    final rows = math.max(1, (measureCount(_score) / perRow).ceil());
    return math.max(1, layoutScore(_score).lanes.length) * rows * (staffH + 18) + 24;
  }
}

class _StaffPainter extends CustomPainter {
  final ScoreData score;
  final Cursor cursor;
  final ({int lane, double s, int p})? sel;
  final double width;
  _StaffPainter(this.score, this.cursor, this.width, this.sel);

  @override
  void paint(Canvas canvas, Size size) {
    final n = layoutScore(score);
    final measures = measureCount(score);
    final sysWidth = width - marginL - marginR;
    final perRow = math.max(1, (sysWidth / measureMinW).floor());
    final measureW = sysWidth / perRow;
    final rows = math.max(1, (measures / perRow).ceil());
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
        final count = (measures - m0).clamp(0, perRow);
        if (count == 0) continue;
        final x0 = marginL;
        for (var l = 0; l < 5; l++) {
          canvas.drawLine(Offset(x0, rowTop + l * lineGap), Offset(x0 + count * measureW, rowTop + l * lineGap), linePaint);
        }
        txt(treble ? '𝄞' : '𝄢', x0 - 34, rowTop + staffH + 4, staffH + 6);
        for (var i = 0; i < accCount; i++) {
          txt(accGlyph, x0 - 26 + i * 11, rowTop + stepY(accPos[i]) + 1, 16);
        }
        if (li == 0 && row == 0) {
          txt('${n.timeSig[0]}', x0 + 26, rowTop + lineGap * 1.6 - 12, 16, bold: true);
          txt('${n.timeSig[1]}', x0 + 26, rowTop + lineGap * 3.4 - 12, 16, bold: true);
        }
        for (var mi = 0; mi < count; mi++) {
          final mx = x0 + mi * measureW;
          canvas.drawLine(Offset(mx, rowTop), Offset(mx, rowTop + staffH), linePaint);
          if (mi == 0) txt('${m0 + mi + 1}', mx + 3, rowTop - 12, 9);
          final m = lane.measures[m0 + mi];
          var nx = mx + 8 + (li == 0 && row == 0 && mi == 0 ? firstMeasurePad : 0);
          for (final note in m.notes) {
            _drawNote(canvas, nx, rowTop, note, notePaint, linePaint, txt);
            nx += math.max(16.0, note.dur * 14);
          }
        }
        final xEnd = x0 + count * measureW;
        canvas.drawLine(Offset(xEnd - 4, rowTop), Offset(xEnd - 4, rowTop + staffH), Paint()..color = const Color(0xFFCFC6B8)..strokeWidth = 3);
        canvas.drawLine(Offset(xEnd, rowTop), Offset(xEnd, rowTop + staffH), linePaint);
      }
    }

    // note sélectionnée (contour rouge)
    final selNote = sel;
    if (selNote != null) {
      final bpm2 = beatsPerMeasure(n.timeSig);
      final measure = (selNote.s / bpm2).floor();
      final row = measure ~/ perRow;
      final mi = measure % perRow;
      final laneNotes = n.lanes[selNote.lane].measures[measure].notes;
      final matches = laneNotes.where((nn) => stepToPitch(nn.step, n.keySig) == selNote.p).toList();
      final note = matches.isEmpty ? null : matches.first;
      if (note != null) {
        final mx = marginL + mi * measureW;
        final rowTop = 12 + selNote.lane * rows * (staffH + 18) + row * (staffH + 18);
        var nx = mx + 8 + (selNote.lane == 0 && row == 0 && mi == 0 ? firstMeasurePad : 0);
        for (final nn in laneNotes) {
          if (identical(nn, note)) break;
          nx += math.max(16.0, nn.dur * 14);
        }
        canvas.drawOval(
            Rect.fromCenter(center: Offset(nx, rowTop + stepY(note.step)), width: 16, height: 13),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = const Color(0xFFFF5544)
              ..strokeWidth = 2);
      }
    }

    // curseur
    if (cursor.lane < n.lanes.length) {
      final row = cursor.measure ~/ perRow;
      final mi = cursor.measure % perRow;
      final cx = marginL + mi * measureW + 8 + (cursor.measure == 0 && mi == 0 ? firstMeasurePad : 0) + (cursor.beat / bpm) * (measureW - 16);
      final cy = 12 + cursor.lane * rows * (staffH + 18) + row * (staffH + 18);
      canvas.drawLine(Offset(cx, cy - 6), Offset(cx, cy + staffH + 6), Paint()..color = AppColors.primary..strokeWidth = 2);
    }
  }

  void _drawNote(Canvas canvas, double x, double rowTop, NotationNote note, Paint notePaint, Paint linePaint, void Function(String, double, double, double, {bool bold}) txt) {
    final y = rowTop + stepY(note.step);
    if (note.acc != null) {
      txt(note.acc == 'sharp' ? '♯' : note.acc == 'flat' ? '♭' : '♮', x - 10, y - 6, 14);
    }
    for (var s = -2; s >= note.step; s -= 2) {
      canvas.drawLine(Offset(x - 7, rowTop + stepY(s)), Offset(x + 7, rowTop + stepY(s)), linePaint);
    }
    for (var s = 10; s <= note.step; s += 2) {
      canvas.drawLine(Offset(x - 7, rowTop + stepY(s)), Offset(x + 7, rowTop + stepY(s)), linePaint);
    }
    final head = Paint()..color = notePaint.color;
    canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 9.2, height: 6.8), head);
    if (note.hollow) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 9.2, height: 6.8),
          Paint()..color = const Color(0xFF161310));
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 9.2, height: 6.8),
          Paint()..style = PaintingStyle.stroke..color = const Color(0xFFCFC6B8)..strokeWidth = 1.6);
    }
    final up = note.step < 4;
    final stemPaint = Paint()..color = const Color(0xFFCFC6B8);
    if (up) {
      canvas.drawLine(Offset(x + 4.4, y - 1), Offset(x + 4.4, y - lineGap * 3.5), stemPaint);
    } else {
      canvas.drawLine(Offset(x - 4.4, y + 1), Offset(x - 4.4, y + lineGap * 3.5), stemPaint);
    }
    final flagPaint = Paint()..color = const Color(0xFFCFC6B8);
    for (var f = 0; f < note.flags; f++) {
      final fy = up ? y - lineGap * 3.5 + f * 6 : y + lineGap * 3.5 - f * 6;
      final p = Path()
        ..moveTo(up ? x + 4.4 : x - 4.4, fy)
        ..quadraticBezierTo(up ? x + 12 : x - 12, fy + (up ? 3 : -3), up ? x + 8 : x - 8, fy + (up ? 9 : -9))
        ..quadraticBezierTo(up ? x + 6 : x - 6, fy + (up ? 5 : -5), up ? x + 4.4 : x - 4.4, fy + (up ? 2 : -2))
        ..close();
      canvas.drawPath(p, flagPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StaffPainter old) => old.score != score || old.cursor != cursor || old.sel != sel;
}
