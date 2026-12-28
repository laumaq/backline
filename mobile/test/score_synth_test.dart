import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/score_midi.dart';
import 'package:backline/core/score_notation.dart';
import 'package:backline/core/score_synth.dart';

void synthTests() {
  test('midiToFreq : la4 = 440 Hz', () {
    expect(midiToFreq(69), 440.0);
    expect(midiToFreq(60), closeTo(261.6256, 0.01));
  });

  test('durée = max(s+d), min 4 temps', () {
    final s = ScoreData(tempo: 120);
    expect(scoreDurationBeats(s), 4.0);
    s.lanes.add(ScoreLane(
        instrument: 'piano',
        notes: [const ScoreNote(p: 60, s: 8, d: 2, v: 1)]));
    expect(scoreDurationBeats(s), 10.0);
  });

  test('renderScore : longueur conforme au tempo', () {
    final s = ScoreData(
        tempo: 120,
        lanes: [ScoreLane(instrument: 'piano', notes: [const ScoreNote(p: 69, s: 0, d: 1, v: 1)])]);
    final out = renderScore(s, 8000);
    expect(out.length, (4.5 * 8000).ceil());
  });

  test('renderScore : déterministe et non silencieux pour chaque banque', () {
    for (final instrument in instruments) {
      ScoreData mk() => ScoreData(tempo: 100, lanes: [
            ScoreLane(instrument: instrument, notes: [
              ScoreNote(p: instrument == 'drums' ? 36 : 60, s: 0, d: 1, v: 0.9),
              ScoreNote(p: instrument == 'drums' ? 38 : 64, s: 1, d: 1, v: 0.9),
              ScoreNote(p: instrument == 'drums' ? 42 : 67, s: 2, d: 1, v: 0.9),
            ]),
          ]);
      final a = renderScore(mk(), 8000);
      final b = renderScore(mk(), 8000);
      expect(a.sublist(0, 1000), b.sublist(0, 1000), reason: '$instrument déterministe');
      var energy = 0.0;
      for (final s in a) {
        energy += s * s;
      }
      expect(energy, greaterThan(0.001), reason: '$instrument produit du son');
    }
  });

  test('le tempo change la durée du rendu', () {
    ScoreData mk(int tempo) => ScoreData(
        tempo: tempo,
        lanes: [ScoreLane(instrument: 'piano', notes: [const ScoreNote(p: 60, s: 0, d: 4, v: 1)])]);
    expect(renderScore(mk(60), 8000).length, greaterThan(renderScore(mk(240), 8000).length));
  });

  test('encodeWav produit un WAV valide', () {
    final pcm = renderScore(
        ScoreData(tempo: 120, lanes: [
          ScoreLane(instrument: 'piano', notes: [const ScoreNote(p: 69, s: 0, d: 1, v: 1)])
        ]), 8000);
    final wav = encodeWav(pcm, 8000);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wav.length, 44 + pcm.length * 2);
    final bd = ByteData.view(wav.buffer);
    expect(bd.getUint32(40, Endian.little), pcm.length * 2);
  });

  test('aller-retour JSON du modèle', () {
    final s = ScoreData(tempo: 132, lanes: [
      ScoreLane(instrument: 'guitar_drive', notes: [const ScoreNote(p: 64, s: 0.5, d: 1.5, v: 0.8)]),
      ScoreLane(instrument: 'drums', notes: [const ScoreNote(p: 36, s: 0, d: 1, v: 1)]),
    ]);
    final back = ScoreData.fromJson(s.toJson());
    expect(back.tempo, 132);
    expect(back.lanes.length, 2);
    expect(back.lanes[0].instrument, 'guitar_drive');
    expect(back.lanes[0].notes.first.p, 64);
    expect(back.lanes[0].notes.first.d, 1.5);
    expect(back.lanes[1].notes.first.p, 36);
  });
}

void notationTests() {
  group('notation', () {
    test('stepToPitch : mi4 = step 0, fa# en ré majeur', () {
      expect(stepToPitch(0, 0), 64);
      expect(stepToPitch(1, 0), 65); // fa4
      expect(stepToPitch(1, 2), 66); // fa# (ré majeur)
    });

    test('insertNoteAt : pose une note et avance le curseur', () {
      var sc = ScoreData(tempo: 120, lanes: [ScoreLane(instrument: 'piano')]);
      var r = insertNoteAt(sc, const Cursor(lane: 0, measure: 0, beat: 0), 0, 1, null);
      expect(r.score.lanes[0].notes.length, 1);
      expect(r.score.lanes[0].notes[0].p, 64);
      expect(r.cursor.beat, 1);
      var cur = r.cursor;
      sc = r.score;
      for (var i = 0; i < 3; i++) {
        final r2 = insertNoteAt(sc, cur, 2, 1, null);
        sc = r2.score;
        cur = r2.cursor;
      }
      expect(cur.measure, 1);
      expect(cur.beat, 0);
      expect(sc.lanes[0].notes.length, 4);
    });

    test('insertNoteAt : re-clic supprime, altération décale la hauteur', () {
      var sc = ScoreData(lanes: [ScoreLane(instrument: 'piano')]);
      final r = insertNoteAt(sc, const Cursor(lane: 0, measure: 0, beat: 0), 0, 1, null);
      final r2 = insertNoteAt(r.score, const Cursor(lane: 0, measure: 0, beat: 0), 0, 1, null);
      expect(r2.score.lanes[0].notes.length, 0);
      final r3 = insertNoteAt(sc, const Cursor(lane: 0, measure: 0, beat: 0), 0, 1, 'sharp');
      expect(r3.score.lanes[0].notes[0].p, 65);
      expect(r3.score.lanes[0].notes[0].acc, 'sharp');
    });

    test('layoutScore : mesures 4/4, batterie exclue, armure appliquée', () {
      final sc = ScoreData(tempo: 120, keySig: 2, timeSig: [4, 4], lanes: [
        ScoreLane(instrument: 'piano', notes: [
          const ScoreNote(p: 65, s: 0, d: 1, v: 1),
          const ScoreNote(p: 64, s: 4, d: 1, v: 1),
        ]),
        ScoreLane(instrument: 'drums', notes: [const ScoreNote(p: 36, s: 0, d: 1, v: 1)]),
      ]);
      final n = layoutScore(sc);
      expect(n.lanes.length, 2);
      expect(n.lanes[0].percu, isFalse);
      expect(n.lanes[1].percu, isTrue);
      expect(n.lanes[0].measures.length, 2);
      expect(n.lanes[0].measures[0].notes[0].acc, 'sharp');
      expect(n.lanes[0].measures[1].notes[0].acc, isNull);
    });

    test('midi : scoreToMidi produit un SMF format 1 valide', () {
      final sc = ScoreData(lanes: [
        ScoreLane(instrument: 'piano', notes: [
          const ScoreNote(p: 64, s: 0, d: 1, v: 1),
          const ScoreNote(p: 67, s: 1, d: 1, v: 1, lyric: 'do'),
        ]),
        ScoreLane(instrument: 'drums', notes: [const ScoreNote(p: 36, s: 0, d: 0.5, v: 1)]),
      ]);
      final midi = scoreToMidi(sc);
      final head = String.fromCharCodes(midi.sublist(0, 4));
      expect(head, 'MThd');
      expect((midi[10] << 8) | midi[11], 2); // 2 pistes
      expect((midi[12] << 8) | midi[13], 480); // PPQ
      final txt = String.fromCharCodes(midi);
      expect(txt.split('MTrk').length - 1, 2);
      expect(midi.contains(0x90), isTrue); // note on canal 0
      expect(midi.contains(0x99), isTrue); // batterie canal 9
    });

    test('effectiveBeats tuplet + dynVelocity + layoutScore propage', () {
      const t = ScoreNote(p: 64, s: 0, d: 1, v: 1, tuplet: 3);
      expect((effectiveBeats(t) - 2 / 3).abs() < 1e-9, isTrue);
      expect(dynVelocity('p'), 0.6);
      expect(dynVelocity(null), 1.0);
      final sc = ScoreData(lanes: [
        ScoreLane(instrument: 'piano', notes: [
          const ScoreNote(p: 64, s: 0, d: 1, v: 1, tie: true, tuplet: 3, dyn: 'f'),
        ]),
      ]);
      final n = layoutScore(sc);
      final m0 = n.lanes[0].measures[0].notes[0];
      expect(m0.tie, isTrue);
      expect(m0.tuplet, 3);
      expect(m0.dyn, 'f');
    });

    test('pasteNoteAt : garde lane invalide + copie tous les champs', () {
      final sc = ScoreData(lanes: [
        ScoreLane(instrument: 'piano', notes: [
          const ScoreNote(p: 64, s: 0, d: 1, v: 1, lyric: 'a', tie: true, tuplet: 3, dyn: 'f'),
        ]),
      ]);
      // lane invalide -> aucun crash, score inchangé
      final bad = pasteNoteAt(sc, const Cursor(lane: 9, measure: 0, beat: 0), sc.lanes[0].notes[0]);
      expect(bad.score.lanes[0].notes.length, 1);
      final r = pasteNoteAt(sc, const Cursor(lane: 0, measure: 0, beat: 2), sc.lanes[0].notes[0]);
      final n = r.score.lanes[0].notes[1];
      expect(n.s, 2);
      expect(n.lyric, 'a');
      expect(n.tie, isTrue);
      expect(n.tuplet, 3);
      expect(n.dyn, 'f');
    });

    test('updateNote : clearAcc efface l\'altération', () {
      final sc = ScoreData(lanes: [
        ScoreLane(instrument: 'piano', notes: [const ScoreNote(p: 65, s: 0, d: 1, v: 1, acc: 'sharp')]),
      ]);
      final s2 = updateNote(sc, 0, 0, 65, clearAcc: true);
      expect(s2.lanes[0].notes[0].acc, isNull);
    });

    test('snapBeat : 4/4 noires -> temps entiers, clamp fin de mesure', () {
      expect(snapBeat(0.2, 1, 4), 0);
      expect(snapBeat(0.6, 1, 4), 1);
      expect(snapBeat(2.49, 1, 4), 2);
      expect(snapBeat(3.9, 1, 4), 3);
      expect(snapBeat(0.3, 0.5, 4), 0.5);
      expect(snapBeat(3.9, 4, 4), 0);
      expect(snapBeat(1.2, 1, 4, dot: true), 1.5);
    });

    test('hitNote : tolérance autour du clic, note d\'accord', () {
      final sc = ScoreData(lanes: [
        ScoreLane(instrument: 'piano', notes: [
          const ScoreNote(p: 64, s: 0, d: 1, v: 1), // mi4 step 0
          const ScoreNote(p: 71, s: 0, d: 1, v: 1), // si4 step 4 (accord)
          const ScoreNote(p: 67, s: 2, d: 1, v: 1), // sol4 step 2 au temps 2
        ]),
      ]);
      final h = hitNote(sc, 0, 0, 2.2, 2, 1);
      expect(h?.p, 67);
      expect(hitNote(sc, 0, 0, 0.1, 0, 1)?.p, 64);
      expect(hitNote(sc, 0, 0, 0.1, 4, 1)?.p, 71);
      expect(hitNote(sc, 0, 0, 1.0, 2, 1), isNull);
    });

    test('noteAt / removeNote / updateNote + accord', () {
      var sc = ScoreData(lanes: [ScoreLane(instrument: 'piano', notes: [const ScoreNote(p: 64, s: 0, d: 1, v: 1)])]);
      const cur = Cursor(lane: 0, measure: 0, beat: 0);
      expect(noteAt(sc, cur, 0)?.p, 64);
      expect(noteAt(sc, cur, 2), isNull);
      final s2 = updateNote(sc, 0, 0, 64, d: 2, acc: 'sharp');
      expect(s2.lanes[0].notes[0].d, 2);
      expect(s2.lanes[0].notes[0].acc, 'sharp');
      expect(removeNote(sc, 0, 0, 64).lanes[0].notes.length, 0);
      final a = insertNoteAt(ScoreData(lanes: [ScoreLane(instrument: 'piano')]), const Cursor(lane: 0, measure: 0, beat: 0), 0, 1, null);
      final b = insertNoteAt(a.score, const Cursor(lane: 0, measure: 0, beat: 0), 4, 1, null);
      expect(b.score.lanes[0].notes.length, 2); // accord
    });

    test('layoutScore : 6/8 = 3 temps par mesure', () {
      final sc = ScoreData(tempo: 120, timeSig: [6, 8], lanes: [
        ScoreLane(instrument: 'piano', notes: [
          const ScoreNote(p: 60, s: 0, d: 1, v: 1),
          const ScoreNote(p: 62, s: 3, d: 1, v: 1),
        ]),
      ]);
      expect(layoutScore(sc).lanes[0].measures.length, 2);
    });
  });
}

void main() {
  synthTests();
  notationTests();
}
