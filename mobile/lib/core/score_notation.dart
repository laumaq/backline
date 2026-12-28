// ---------------------------------------------------------------------------
// Mise en page de la notation musicale (pur, testable) — miroir de
// src/lib/scoreNotation.ts côté web. Produit des mesures avec notes
// positionnées en "steps" diatoniques relatifs (0 = mi4, ligne du bas en
// clé de sol).
// ---------------------------------------------------------------------------

import 'dart:math' as math;

import 'score_synth.dart';
// effectiveBeats vient de score_synth.dart

const List<int> _sharpOrder = [5, 0, 7, 2, 9, 4, 11]; // F C G D A E B (pc)
const List<int> _flatOrder = [10, 3, 8, 1, 6, 11, 4]; // B E A D G C F (pc)

/// pc -> [index lettre diatonique 0..6, altération implicite]
const List<List<dynamic>> _pcToLetter = [
  [0, null], [0, 'sharp'], [1, null], [1, 'sharp'], [2, null],
  [3, null], [3, 'sharp'], [4, null], [4, 'sharp'], [5, null],
  [5, 'sharp'], [6, null],
];

class KeySigInfo {
  final List<int> sharps;
  final List<int> flats;
  const KeySigInfo(this.sharps, this.flats);
}

KeySigInfo keySigInfo(int keySig) {
  final k = keySig.clamp(-7, 7);
  return KeySigInfo(
    k > 0 ? _sharpOrder.sublist(0, k) : const [],
    k < 0 ? _flatOrder.sublist(0, -k) : const [],
  );
}

/// Step diatonique absolu d'une hauteur MIDI (do4 = 28). */
int diatonicStep(int pitch) {
  final octave = pitch ~/ 12 - 1;
  final pc = ((pitch % 12) + 12) % 12;
  final letter = _pcToLetter[pc][0] as int;
  return octave * 7 + letter;
}

/// Altération effective d'une note (explicite > armure).
String? effectiveAccidental(ScoreNote note, int keySig) {
  if (note.acc != null) return note.acc;
  final k = keySigInfo(keySig);
  final pc = ((note.p % 12) + 12) % 12;
  if (k.sharps.contains(pc)) return 'sharp';
  if (k.flats.contains(pc)) return 'flat';
  return null;
}

/// Durée notée la plus proche (en temps) : 4, 2, 1, 0.5, 0.25.
double notationDuration(double d) {
  const options = [4.0, 2.0, 1.0, 0.5, 0.25];
  var best = options.first;
  for (final o in options) {
    if ((o - d).abs() <= (best - d).abs()) best = o;
  }
  return best;
}

class NotationNote {
  final int step; // relatif : 0 = mi4 (ligne du bas, clé de sol)
  final String? acc;
  final double dur; // durée écrite
  final double eff; // durée effective (pointée x1.5)
  final double beat; // position dans la mesure
  final bool hollow;
  final int flags; // 0, 1 (croche), 2 (double croche)
  final bool rest;
  final bool dot;
  final String? lyric; // parole affichée sous la portée
  final bool tie;
  final bool slur;
  final int? tuplet;
  final String? dyn;
  const NotationNote({
    required this.step,
    this.acc,
    required this.dur,
    required this.eff,
    required this.beat,
    required this.hollow,
    required this.flags,
    this.rest = false,
    this.dot = false,
    this.lyric,
    this.tie = false,
    this.slur = false,
    this.tuplet,
    this.dyn,
  });
}

class NotationMeasure {
  final List<NotationNote> notes;
  final double beats;
  const NotationMeasure(this.notes, this.beats);
}

class NotationLane {
  final String instrument;
  final bool percu; // portée percussion (1 ligne, têtes en x)
  final List<NotationMeasure> measures;
  const NotationLane(this.instrument, this.measures, {this.percu = false});
}

class NotationData {
  final String clef;
  final int keySig;
  final List<int> timeSig;
  final List<NotationLane> lanes;
  const NotationData(this.clef, this.keySig, this.timeSig, this.lanes);
}

double beatsPerMeasure(List<int> timeSig) => timeSig[0] * (4 / timeSig[1]);

/// Convertit une partition en notation (par mesure de timeSig). */
NotationData layoutScore(ScoreData score) {
  final clef = score.clef;
  final keySig = score.keySig;
  final timeSig = score.timeSig;
  final bpm = beatsPerMeasure(timeSig);
  final lanes = <NotationLane>[];
  for (final lane in score.lanes) {
    final sorted = [...lane.notes]..sort((a, b) => a.s.compareTo(b.s));
    var max = bpm;
    for (final n in sorted) {
      final e = n.s + effectiveBeats(n);
      if (e > max) max = e;
    }
    final count = (max / bpm).ceil();
    final measures = <NotationMeasure>[];
    for (var m = 0; m < count; m++) {
      final start = m * bpm;
      final notes = sorted
          .where((n) => n.s >= start && n.s < start + bpm)
          .map((n) {
        final dur = notationDuration(n.d);
        final percu = lane.instrument == 'drums';
        return NotationNote(
          step: n.rest ? 0 : percu ? 0 : diatonicStep(n.p) - 30,
          acc: n.rest ? null : effectiveAccidental(n, keySig),
          dur: dur,
          eff: effectiveBeats(n),
          beat: n.s - start,
          hollow: dur >= 2,
          flags: dur == 0.5 ? 1 : dur == 0.25 ? 2 : 0,
          rest: n.rest,
          dot: n.dot,
          lyric: n.lyric,
          tie: n.tie,
          slur: n.slur,
          tuplet: n.tuplet,
          dyn: n.dyn,
        );
      }).toList();
      measures.add(NotationMeasure(notes, bpm));
    }
    lanes.add(NotationLane(lane.instrument, measures, percu: lane.instrument == 'drums'));
  }
  return NotationData(clef, keySig, timeSig, lanes);
}

// ---------------------------------------------------------------------------
// Édition sur la portée
// ---------------------------------------------------------------------------

/// Hauteur MIDI d'un step de portée (armure appliquée). step 0 = mi4.
int stepToPitch(int step, int keySig) {
  final abs = 30 + step;
  final octave = abs ~/ 7;
  final letter = abs % 7;
  const letterPc = [0, 2, 4, 5, 7, 9, 11];
  var pitch = (octave + 1) * 12 + letterPc[letter];
  final k = keySigInfo(keySig);
  if (k.sharps.contains(letterPc[letter])) pitch += 1;
  if (k.flats.contains(letterPc[letter])) pitch -= 1;
  return pitch;
}

/// Inverse de stepToPitch : hauteur -> step diatonique (arrondi au plus proche).
int pitchToStep(int pitch, int keySig) {
  final k = keySigInfo(keySig);
  var best = 0;
  var bestDist = 1 << 30;
  for (var step = -30; step <= 34; step++) {
    final abs = 30 + step;
    final octave = abs ~/ 7;
    final letter = abs % 7;
    const letterPc = [0, 2, 4, 5, 7, 9, 11];
    var p = (octave + 1) * 12 + letterPc[letter];
    if (k.sharps.contains(letterPc[letter])) p += 1;
    if (k.flats.contains(letterPc[letter])) p -= 1;
    final d = (p - pitch).abs();
    if (d < bestDist) {
      bestDist = d;
      best = step;
    }
  }
  return best;
}

/// Aimante un temps libre sur la grille de la durée choisie (4/4, noires -> 0,1,2,3).
double snapBeat(double beatRaw, double dur, double bpm, {bool dot = false}) {
  final durEff = dur * (dot ? 1.5 : 1);
  final maxBeat = math.max(0.0, bpm - durEff);
  final snapped = (beatRaw / durEff).round() * durEff;
  return math.max(0.0, math.min(maxBeat, snapped));
}

/// Note la plus proche d'un clic (même mesure), tolérance 1/2 durée en x et +-1 step en y.
({double s, int p})? hitNote(
  ScoreData score,
  int lane,
  int measure,
  double beatRaw,
  int stepRaw,
  double dur, {
  bool dot = false,
}) {
  final bpm = beatsPerMeasure(score.timeSig);
  final l = score.lanes[lane];
  if (l == null) return null;
  final durEff = dur * (dot ? 1.5 : 1);
  final sTarget = measure * bpm + beatRaw;
  ({double s, int p})? best;
  var bestDist = double.infinity;
  for (final n in l.notes) {
    if (n.rest) continue;
    final step = pitchToStep(n.p, score.keySig);
    if ((step - stepRaw).abs() > 1) continue;
    // tolérance stricte : moitié gauche de l'intervalle = sélection, moitié droite = insertion
    final tol = math.max(math.min(durEff, effectiveBeats(n)) / 2, 0.25);
    final dist = (n.s - sTarget).abs();
    if (dist < tol && dist < bestDist) {
      bestDist = dist;
      best = (s: n.s, p: n.p);
    }
  }
  return best;
}

class Cursor {
  final int lane;
  final int measure;
  final double beat;
  const Cursor({required this.lane, required this.measure, required this.beat});
}

/// Nombre de mesures nécessaires pour contenir les notes.
int measureCount(ScoreData score) {
  final bpm = beatsPerMeasure(score.timeSig);
  var max = bpm;
  for (final l in score.lanes) {
    for (final n in l.notes) {
      final e = n.s + effectiveBeats(n);
      if (e > max) max = e;
    }
  }
  return _max(1, (max / bpm).ceil());
}

int _max(int a, int b) => a > b ? a : b;

/// Insère (ou retire si identique) à la position du curseur ; avance le curseur.
({ScoreData score, Cursor cursor}) insertNoteAt(
  ScoreData score,
  Cursor cursor,
  int step,
  double dur,
  String? acc, {
  bool rest = false,
  bool dot = false,
  bool tie = false,
  bool slur = false,
  int? tuplet,
  String? dyn,
}) {
  final bpm = beatsPerMeasure(score.timeSig);
  final s = cursor.measure * bpm + cursor.beat;
  var pitch = stepToPitch(step, score.keySig);
  final lanes = score.lanes
      .map((l) => ScoreLane(instrument: l.instrument, notes: [...l.notes]))
      .toList();
  if (cursor.lane >= lanes.length) return (score: score, cursor: cursor);
  final lane = lanes[cursor.lane];
  final pStored = acc == 'sharp' ? pitch + 1 : acc == 'flat' ? pitch - 1 : pitch;
  final i = lane.notes.indexWhere((n) => (n.s - s).abs() < 1e-6 && n.p == pStored && n.rest == rest);
  if (i >= 0) {
    lane.notes.removeAt(i);
  } else {
    if (acc == 'sharp') pitch += 1;
    if (acc == 'flat') pitch -= 1;
    lane.notes.add(ScoreNote(p: pitch, s: s, d: dur, v: 0.9, acc: acc, rest: rest, dot: dot, tie: tie, slur: slur, tuplet: tuplet, dyn: dyn));
    lane.notes.sort((a, b) => a.s.compareTo(b.s) == 0 ? a.p.compareTo(b.p) : a.s.compareTo(b.s));
  }
  var beat = cursor.beat + dur * (dot ? 1.5 : 1) * ((tuplet != null && tuplet >= 2) ? 2 / tuplet : 1);
  var measure = cursor.measure;
  while (beat >= bpm - 1e-9) {
    beat -= bpm;
    measure += 1;
  }
  return (
    score: ScoreData(tempo: score.tempo, clef: score.clef, keySig: score.keySig, timeSig: score.timeSig, perRow: score.perRow, lanes: lanes),
    cursor: Cursor(lane: cursor.lane, measure: measure, beat: beat),
  );
}

/// Note exacte à une position (mesure, temps, step), ou null.
/// Colle une copie d'une note à la position du curseur, avance le curseur de sa durée.
({ScoreData score, Cursor cursor}) pasteNoteAt(ScoreData score, Cursor cursor, ScoreNote note) {
  final bpm = beatsPerMeasure(score.timeSig);
  final s = cursor.measure * bpm + cursor.beat;
  final lanes = score.lanes
      .map((l) => ScoreLane(instrument: l.instrument, notes: [...l.notes]))
      .toList();
  if (cursor.lane >= lanes.length) return (score: score, cursor: cursor);
  final lane = lanes[cursor.lane];
  lane.notes.add(ScoreNote(
      p: note.p, s: s, d: note.d, v: note.v, acc: note.acc, rest: note.rest, dot: note.dot,
      lyric: note.lyric, tie: note.tie, slur: note.slur, tuplet: note.tuplet, dyn: note.dyn));
  lane.notes.sort((a, b) => a.s.compareTo(b.s) == 0 ? a.p.compareTo(b.p) : a.s.compareTo(b.s));
  var beat = cursor.beat + effectiveBeats(note);
  var measure = cursor.measure;
  while (beat >= bpm - 1e-9) {
    beat -= bpm;
    measure += 1;
  }
  return (
    score: ScoreData(tempo: score.tempo, clef: score.clef, keySig: score.keySig, timeSig: score.timeSig, perRow: score.perRow, lanes: lanes),
    cursor: Cursor(lane: cursor.lane, measure: measure, beat: beat),
  );
}

ScoreNote? noteAt(ScoreData score, Cursor cursor, int step) {
  final bpm = beatsPerMeasure(score.timeSig);
  final s = cursor.measure * bpm + cursor.beat;
  final p = stepToPitch(step, score.keySig);
  final lane = score.lanes[cursor.lane];
  if (lane == null) return null;
  for (final n in lane.notes) {
    if ((n.s - s).abs() < 1e-6 && !n.rest && (n.p - p).abs() <= 1) return n;
  }
  return null;
}

ScoreData removeNote(ScoreData score, int lane, double s, int p) {
  final lanes = score.lanes
      .map((l) => ScoreLane(instrument: l.instrument, notes: [...l.notes]))
      .toList();
  if (lane >= lanes.length) return score;
  lanes[lane].notes.removeWhere((n) => (n.s - s).abs() < 1e-6 && n.p == p);
  return ScoreData(
      tempo: score.tempo, clef: score.clef, keySig: score.keySig, timeSig: score.timeSig, lanes: lanes);
}

ScoreData updateNote(ScoreData score, int lane, double s, int p, {double? d, String? acc, bool clearAcc = false, int? pNew, String? lyric, bool clearLyric = false, bool? tie, bool? slur, int? tuplet, bool clearTuplet = false, String? dyn, bool clearDyn = false}) {
  final lanes = score.lanes
      .map((l) => ScoreLane(instrument: l.instrument, notes: [...l.notes]))
      .toList();
  if (lane >= lanes.length) return score;
  for (var i = 0; i < lanes[lane].notes.length; i++) {
    final n = lanes[lane].notes[i];
    if ((n.s - s).abs() < 1e-6 && n.p == p) {
      lanes[lane].notes[i] = ScoreNote(
        p: pNew ?? n.p,
        s: n.s,
        d: d ?? n.d,
        v: n.v,
        acc: clearAcc ? null : (acc ?? n.acc),
        rest: n.rest,
        dot: n.dot,
        lyric: clearLyric ? null : (lyric ?? n.lyric),
        tie: tie ?? n.tie,
        slur: slur ?? n.slur,
        tuplet: clearTuplet ? null : (tuplet ?? n.tuplet),
        dyn: clearDyn ? null : (dyn ?? n.dyn),
      );
    }
  }
  return ScoreData(
      tempo: score.tempo, clef: score.clef, keySig: score.keySig, timeSig: score.timeSig, lanes: lanes);
}

/// Décalage horizontal des notes dans la toute première mesure.
const int firstMeasurePad = 44;
