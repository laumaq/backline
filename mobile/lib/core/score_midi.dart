// ---------------------------------------------------------------------------
// Export MIDI (SMF format 1) d'un ScoreData — miroir de src/lib/midi.ts.
// Une piste (MTrk) par lane ; tempo + signature en tête de la 1re piste ;
// batterie sur le canal 10 (index 9).
// ---------------------------------------------------------------------------

import 'dart:typed_data';

import 'score_synth.dart';

const int _ppq = 480;

/// Programme General MIDI par instrument.
int gmProgram(String instrument) {
  switch (instrument) {
    case 'piano':
      return 0;
    case 'guitar_clean':
      return 25;
    case 'guitar_drive':
      return 29;
    case 'guitar_disto':
      return 30;
    case 'bass':
      return 33;
    case 'drums':
      return 0; // canal 10 spécial
    default:
      return 0;
  }
}

List<int> _varlen(int value) {
  var v = value < 0 ? 0 : value;
  final bytes = [v & 0x7f];
  v >>= 7;
  while (v > 0) {
    bytes.insert(0, (v & 0x7f) | 0x80);
    v >>= 7;
  }
  return bytes;
}

List<int> _u32(int v) => [(v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff];
List<int> _u16(int v) => [(v >> 8) & 0xff, v & 0xff];

/// Construit un fichier MIDI (format 1) à partir du score.
Uint8List scoreToMidi(ScoreData score) {
  final tracks = <List<int>>[];
  for (var li = 0; li < score.lanes.length; li++) {
    final lane = score.lanes[li];
    var channel = li % 16;
    if (lane.instrument == 'drums') {
      channel = 9;
    } else if (channel == 9) {
      channel = 10;
    }
    final events = <({int tick, List<int> data})>[];
    events.add((tick: 0, data: [0xc0 | channel, gmProgram(lane.instrument) & 0x7f]));
    if (li == 0) {
      final micro = (60000000 / score.tempo).round();
      events.add((tick: 0, data: [0xff, 0x51, 0x03, (micro >> 16) & 0xff, (micro >> 8) & 0xff, micro & 0xff]));
      final n = score.timeSig[0];
      final d = score.timeSig[1];
      final dd = (d == 0) ? 2 : (log2(d)).round();
      events.add((tick: 0, data: [0xff, 0x58, 0x04, n & 0xff, dd & 0xff, 24, 8]));
    }
    for (final note in lane.notes) {
      if (note.rest) continue;
      final on = (note.s * _ppq).round();
      final off = ((note.s + effectiveBeats(note)) * _ppq).round();
      final vel = (note.v * 127).round().clamp(1, 127);
      final p = note.p.clamp(0, 127);
      events.add((tick: on, data: [0x90 | channel, p, vel]));
      events.add((tick: on + 1 > off ? on + 1 : off, data: [0x80 | channel, p, 0]));
    }
    events.sort((a, b) => a.tick != b.tick ? a.tick - b.tick : a.data[0] - b.data[0]);
    final trk = <int>[];
    var last = 0;
    for (final e in events) {
      trk.addAll(_varlen(e.tick - last));
      trk.addAll(e.data);
      last = e.tick;
    }
    trk.addAll([..._varlen(0), 0xff, 0x2f, 0x00]);
    tracks.add([..._u32(trk.length), ...trk]);
  }
  final header = <int>[
    0x4d, 0x54, 0x68, 0x64, // MThd
    ..._u32(6),
    ..._u16(1),
    ..._u16(tracks.isEmpty ? 1 : tracks.length),
    ..._u16(_ppq),
  ];
  final body = <int>[];
  for (final t in tracks) {
    body.addAll([0x4d, 0x54, 0x72, 0x6b, ...t]);
  }
  return Uint8List.fromList([...header, ...body]);
}

int log2(int v) {
  var r = 0;
  var x = v;
  while (x > 1) {
    x >>= 1;
    r++;
  }
  return r;
}
