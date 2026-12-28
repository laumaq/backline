// ---------------------------------------------------------------------------
// Partitions écrites (piano-roll) : modèle JSON partagé web/mobile + synthèse
// PCM hors-ligne (miroir de src/lib/score.ts côté web — mêmes algorithmes).
// Note : p = hauteur MIDI, s = départ en temps, d = durée en temps, v = vélocité.
// ---------------------------------------------------------------------------

import 'dart:math';
import 'dart:typed_data';

const List<String> instruments = [
  'piano',
  'guitar_clean',
  'guitar_drive',
  'guitar_disto',
  'bass',
  'drums',
];

class ScoreNote {
  final int p; // hauteur MIDI (batterie : 36=kick, 38=snare, 42=hat, 46=open hat)
  final double s; // départ en temps
  final double d; // durée en temps
  final double v; // vélocité 0..1
  final String? acc; // altération explicite : 'sharp' | 'flat' | 'natural'
  final bool rest; // true = silence (p ignoré)
  final bool dot; // true = note pointée (durée effective x1.5)
  final String? lyric; // parole associée (affichée sous la portée)
  final bool tie; // liaison de prolongation vers la note suivante
  final bool slur; // début de liaison d'expression
  final int? tuplet; // n-olet : 3 = triolet, 5 = quintolet...
  final String? dyn; // nuance : ppp..fff
  const ScoreNote({required this.p, required this.s, required this.d, required this.v, this.acc, this.rest = false, this.dot = false, this.lyric, this.tie = false, this.slur = false, this.tuplet, this.dyn});
  Map<String, dynamic> toJson() => {'p': p, 's': s, 'd': d, 'v': v, if (acc != null) 'acc': acc, if (rest) 'rest': true, if (dot) 'dot': true, if (lyric != null) 'lyric': lyric, if (tie) 'tie': true, if (slur) 'slur': true, if (tuplet != null) 'tuplet': tuplet, if (dyn != null) 'dyn': dyn};
  factory ScoreNote.fromJson(Map<String, dynamic> j) => ScoreNote(
        p: (j['p'] as num).toInt(),
        s: (j['s'] as num).toDouble(),
        d: (j['d'] as num).toDouble(),
        v: (j['v'] as num).toDouble(),
        acc: j['acc'] as String?,
        rest: j['rest'] == true,
        dot: j['dot'] == true, lyric: j['lyric'] as String?, tie: j['tie'] == true, slur: j['slur'] == true, tuplet: (j['tuplet'] as num?)?.toInt(), dyn: j['dyn'] as String?,
      );
}

class ScoreLane {
  String instrument;
  List<ScoreNote> notes;
  ScoreLane({required this.instrument, List<ScoreNote>? notes})
      : notes = notes ?? [];
  Map<String, dynamic> toJson() => {
        'instrument': instrument,
        'notes': notes.map((n) => n.toJson()).toList(),
      };
  factory ScoreLane.fromJson(Map<String, dynamic> j) => ScoreLane(
        instrument: j['instrument'] as String,
        notes: ((j['notes'] as List?) ?? [])
            .map((n) => ScoreNote.fromJson(n as Map<String, dynamic>))
            .toList(),
      );
}

class ScoreData {
  int tempo;
  List<ScoreLane> lanes;
  String clef; // 'treble' | 'bass'
  int keySig; // -7..7
  List<int> timeSig; // ex. [4, 4]
  int perRow; // nb de mesures par ligne (0 = auto)
  ScoreData({
    this.tempo = 120,
    List<ScoreLane>? lanes,
    this.clef = 'treble',
    this.keySig = 0,
    List<int>? timeSig,
    this.perRow = 0,
  })  : lanes = lanes ?? [],
        timeSig = timeSig ?? [4, 4];
  Map<String, dynamic> toJson() => {
        'version': 1,
        'tempo': tempo,
        'clef': clef,
        'keySig': keySig,
        'timeSig': timeSig,
        if (perRow > 0) 'perRow': perRow,
        'lanes': lanes.map((l) => l.toJson()).toList(),
      };
  factory ScoreData.fromJson(Map<String, dynamic> j) => ScoreData(
        tempo: (j['tempo'] as num?)?.toInt() ?? 120,
        clef: (j['clef'] as String?) ?? 'treble',
        keySig: (j['keySig'] as num?)?.toInt() ?? 0,
        timeSig: ((j['timeSig'] as List?)?.map((e) => (e as num).toInt()).toList()) ?? [4, 4],
        perRow: (j['perRow'] as num?)?.toInt() ?? 0,
        lanes: ((j['lanes'] as List?) ?? [])
            .map((l) => ScoreLane.fromJson(l as Map<String, dynamic>))
            .toList(),
      );
}

double midiToFreq(int p) => 440.0 * pow(2, (p - 69) / 12);

double _tanh(double x) {
  if (x > 20) return 1.0;
  if (x < -20) return -1.0;
  final e = exp(2 * x);
  return (e - 1) / (e + 1);
}

/// PRNG déterministe (même algorithme mulberry32 qu'au web, tests inclus).
class _Mulberry32 {
  int _a;
  _Mulberry32(this._a);
  double next() {
    _a = (_a + 0x6D2B79F5) & 0xFFFFFFFF;
    int t = _a;
    t = (t + ((t ^ (t >>> 15)) * (1 | t))) & 0xFFFFFFFF;
    t = (t + ((t ^ (t >>> 7)) * (61 | t))) & 0xFFFFFFFF;
    t = (t ^ (t >>> 14)) & 0xFFFFFFFF;
    return t / 4294967296.0;
  }
}

/// Durée effective en temps (pointée x1.5).
double effectiveBeats(ScoreNote n) {
  final tuplet = (n.tuplet != null && n.tuplet! >= 2) ? (2 / n.tuplet!) : 1.0;
  return n.d * (n.dot ? 1.5 : 1) * tuplet;
}

/// Facteur de vélocité d'une nuance (ppp..fff).
double dynVelocity(String? dyn) {
  switch (dyn) {
    case 'ppp': return 0.3;
    case 'pp': return 0.45;
    case 'p': return 0.6;
    case 'mp': return 0.72;
    case 'mf': return 0.82;
    case 'f': return 0.92;
    case 'ff': return 1.0;
    case 'fff': return 1.08;
    default: return 1.0;
  }
}

/// Durée totale de la partition en temps (min 4).
double scoreDurationBeats(ScoreData score) {
  var max = 4.0;
  for (final lane in score.lanes) {
    for (final n in lane.notes) {
      final e = n.s + effectiveBeats(n);
      if (e > max) max = e;
    }
  }
  return max;
}

void _addPiano(Float32List out, int sr, double start, double dur, double vel, double freq) {
  final i0 = (start * sr).floor();
  final len = min(out.length - i0, ((dur + 2.5) * sr).ceil());
  const harmonics = [1.0, 0.4, 0.2, 0.1, 0.05];
  for (var i = 0; i < len; i++) {
    final t = i / sr;
    final env = min(1.0, t / 0.005) * exp(-2.8 * t);
    var s = 0.0;
    for (var k = 0; k < harmonics.length; k++) {
      s += harmonics[k] * sin(2 * pi * freq * (k + 1) * t);
    }
    out[i0 + i] += s * env * vel * 0.5;
  }
}

void _addBass(Float32List out, int sr, double start, double dur, double vel, double freq) {
  final i0 = (start * sr).floor();
  final len = min(out.length - i0, ((dur + 1.2) * sr).ceil());
  for (var i = 0; i < len; i++) {
    final t = i / sr;
    final env = min(1.0, t / 0.008) * exp(-2.0 * t) * min(1.0, (dur - t) / 0.02 + 1);
    out[i0 + i] +=
        (sin(2 * pi * freq * t) + 0.35 * sin(2 * pi * freq * 2 * t)) * env * vel * 0.6;
  }
}

/// Guitare : Karplus-Strong + waveshaper tanh pour drive/disto.
void _addGuitar(Float32List out, int sr, double start, double dur, double vel, double freq, double drive) {
  final i0 = (start * sr).floor();
  final len = min(out.length - i0, ((dur + 2.0) * sr).ceil());
  final n = max(2, (sr / freq).round());
  final rand = _Mulberry32(0x9E3779B9 ^ (freq * 1000).round() ^ (dur * 100).round());
  final ring = Float32List(n + 1);
  for (var i = 0; i <= n; i++) ring[i] = rand.next() * 2 - 1;
  final damp = drive > 1 ? 0.994 : 0.996;
  for (var i = 0; i < len; i++) {
    final idx = i % (n + 1);
    final prev = ring[idx];
    final next = ring[(idx + 1) % (n + 1)];
    var y = damp * 0.5 * (prev + next);
    if (drive > 1) y = _tanh(drive * y);
    ring[idx] = y;
    final t = i / sr;
    final env = min(1.0, t / 0.004) * exp(-0.6 * t) * min(1.0, (dur + 2 - t) / 0.05 + 1);
    out[i0 + i] += y * env * vel * 0.7;
  }
}

void _addDrum(Float32List out, int sr, double start, int pitch, double vel) {
  final i0 = (start * sr).floor();
  if (pitch == 36 || pitch == 35) {
    final len = min(out.length - i0, (0.5 * sr).ceil());
    var phase = 0.0;
    for (var i = 0; i < len; i++) {
      final t = i / sr;
      final f = 50 + 100 * exp(-t * 30);
      phase += 2 * pi * f / sr;
      out[i0 + i] += sin(phase) * exp(-t * 9) * vel * 0.9;
    }
  } else if (pitch == 38 || pitch == 40) {
    final len = min(out.length - i0, (0.35 * sr).ceil());
    final rand = _Mulberry32(0x51ED ^ pitch);
    for (var i = 0; i < len; i++) {
      final t = i / sr;
      out[i0 + i] += (rand.next() * 2 - 1) * exp(-t * 14) * 0.6 * vel +
          sin(2 * pi * 190 * t) * exp(-t * 12) * 0.5 * vel;
    }
  } else {
    final open = pitch == 46;
    final len = min(out.length - i0, ((open ? 0.4 : 0.08) * sr).ceil());
    final rand = _Mulberry32(0x4A7 ^ pitch);
    var last = 0.0;
    for (var i = 0; i < len; i++) {
      final t = i / sr;
      final w = rand.next() * 2 - 1;
      final hp = w - last;
      last = w;
      out[i0 + i] += hp * exp(-t * (open ? 10 : 45)) * vel * 0.5;
    }
  }
}

/// Rend la partition en PCM mono Float32.
Float32List renderScore(ScoreData score, [int sampleRate = 44100]) {
  final beats = scoreDurationBeats(score);
  final seconds = beats * (60 / score.tempo) + 2.5;
  final out = Float32List((seconds * sampleRate).ceil());
  final beatSec = 60 / score.tempo;
  for (final lane in score.lanes) {
    for (final n in lane.notes) {
      if (n.rest) continue;
      final start = n.s * beatSec;
      final dur = effectiveBeats(n) * beatSec;
      final vel = (n.v * dynVelocity(n.dyn)).clamp(0.05, 1.2);
      switch (lane.instrument) {
        case 'piano':
          _addPiano(out, sampleRate, start, dur, vel, midiToFreq(n.p));
          break;
        case 'bass':
          _addBass(out, sampleRate, start, dur, vel, midiToFreq(n.p));
          break;
        case 'guitar_clean':
          _addGuitar(out, sampleRate, start, dur, vel, midiToFreq(n.p), 1);
          break;
        case 'guitar_drive':
          _addGuitar(out, sampleRate, start, dur, vel, midiToFreq(n.p), 3);
          break;
        case 'guitar_disto':
          _addGuitar(out, sampleRate, start, dur, vel, midiToFreq(n.p), 8);
          break;
        case 'drums':
          _addDrum(out, sampleRate, start, n.p, vel);
          break;
      }
    }
  }
  for (var i = 0; i < out.length; i++) {
    out[i] = _tanh(out[i]);
  }
  return out;
}

/// Encode un PCM Float32 mono en WAV 16 bits (lisible par just_audio).
Uint8List encodeWav(Float32List samples, int sampleRate) {
  final dataSize = samples.length * 2;
  final bytes = BytesBuilder(copy: false);
  void str(String s) => bytes.add(s.codeUnits);
  void u32(int v) => bytes.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
  void u16(int v) => bytes.add([v & 0xFF, (v >> 8) & 0xFF]);
  str('RIFF');
  u32(36 + dataSize);
  str('WAVE');
  str('fmt ');
  u32(16);
  u16(1); // PCM
  u16(1); // mono
  u32(sampleRate);
  u32(sampleRate * 2); // byte rate
  u16(2); // block align
  u16(16); // bits
  str('data');
  u32(dataSize);
  final buf = BytesBuilder(copy: false);
  for (final s in samples) {
    var v = (s.clamp(-1.0, 1.0) * 32767).round();
    buf.add([v & 0xFF, (v >> 8) & 0xFF]);
  }
  bytes.add(buf.toBytes());
  return bytes.toBytes();
}
