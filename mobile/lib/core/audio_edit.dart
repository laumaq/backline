// ---------------------------------------------------------------------------
// Édition audio (port Dart de src/lib/audioEdit.ts côté web) : remplacement
// d'une section d'un morceau par un extrait d'un autre enregistrement, avec
// raccord doux (crossfade) optionnel et égalisation des niveaux (RMS).
// Pur Dart (dart:typed_data uniquement) -> testable hors Flutter.
// ---------------------------------------------------------------------------

import 'dart:math' as math;
import 'dart:typed_data';

class SpliceOptions {
  /// Début de la zone remplacée dans la base (secondes).
  final double startSec;

  /// Fin de la zone remplacée dans la base (secondes).
  final double endSec;

  /// Début de l'extrait dans la source (secondes).
  final double srcStartSec;

  /// Fin de l'extrait dans la source (secondes).
  final double srcEndSec;

  /// Durée du crossfade à chaque jonction (0 = coupe sèche).
  final double fadeSec;

  /// Gain appliqué à l'extrait (1 = aucun).
  final double gain;

  const SpliceOptions({
    required this.startSec,
    required this.endSec,
    required this.srcStartSec,
    required this.srcEndSec,
    this.fadeSec = 0,
    this.gain = 1,
  });
}

class SplicePlan {
  final int s0;
  final int s1;
  final int a0;
  final int a1;
  final int insertLen;
  final int outLen;
  final int fStart;
  final int fEnd;
  const SplicePlan({
    required this.s0,
    required this.s1,
    required this.a0,
    required this.a1,
    required this.insertLen,
    required this.outLen,
    required this.fStart,
    required this.fEnd,
  });
}

int _clamp(int v, int min, int max) => v < min ? min : (v > max ? max : v);

/// Résout et borne les plages d'échantillons du splice.
SplicePlan resolveSplice(
  int baseLen,
  int srcLen,
  int sampleRate,
  SpliceOptions opts,
) {
  final s0 = _clamp((opts.startSec * sampleRate).round(), 0, baseLen);
  final s1 = _clamp((opts.endSec * sampleRate).round(), 0, baseLen);
  final a0 = _clamp((opts.srcStartSec * sampleRate).round(), 0, srcLen);
  final a1 = _clamp((opts.srcEndSec * sampleRate).round(), 0, srcLen);
  if (s1 <= s0) throw ArgumentError('La zone à remplacer est vide.');
  if (a1 <= a0) throw ArgumentError("L'extrait source est vide.");

  final insertLen = a1 - a0;
  final outLen = s0 + insertLen + (baseLen - s1);

  final f = math.max(0, (opts.fadeSec * sampleRate).round());
  final fStart = math.min(f, math.min(insertLen ~/ 2, s0));
  final fEnd = math.min(f, math.min(insertLen - fStart, baseLen - s1));

  return SplicePlan(
    s0: s0,
    s1: s1,
    a0: a0,
    a1: a1,
    insertLen: insertLen,
    outLen: outLen,
    fStart: fStart,
    fEnd: fEnd,
  );
}

/// RMS d'une plage d'échantillons.
double rmsOf(Float32List ch, int from, int to) {
  final a = _clamp(from, 0, ch.length);
  final b = _clamp(to, a, ch.length);
  var sum = 0.0;
  for (var i = a; i < b; i++) {
    sum += ch[i] * ch[i];
  }
  return math.sqrt(sum / math.max(1, b - a));
}

/// Pic d'amplitude d'une plage d'échantillons.
double peakOf(Float32List ch, int from, int to) {
  final a = _clamp(from, 0, ch.length);
  final b = _clamp(to, a, ch.length);
  var peak = 0.0;
  for (var i = a; i < b; i++) {
    final v = ch[i].abs();
    if (v > peak) peak = v;
  }
  return peak;
}

/// Gain pour égaliser le RMS de l'extrait sur la zone remplacée, borné pour
/// ne pas saturer (pic * gain <= 0.99) ni amplifier démesurément le silence.
double levelMatchGain(
  Float32List insertSeg,
  double targetRms, {
  double maxGain = 10,
}) {
  final insertRms = rmsOf(insertSeg, 0, insertSeg.length);
  if (insertRms < 1e-6 || targetRms < 1e-6) return 1;
  var gain = targetRms / insertRms;
  gain = math.min(gain, maxGain);
  final peak = peakOf(insertSeg, 0, insertSeg.length);
  if (peak > 0 && peak * gain > 0.99) gain = 0.99 / peak;
  return gain;
}

/// Remplace la zone [startSec, endSec) de [base] par l'extrait
/// [srcStartSec, srcEndSec) de [insert], avec crossfade linéaire aux
/// jonctions et gain sur l'extrait.
Float32List spliceChannel(
  Float32List base,
  Float32List insert,
  int sampleRate,
  SpliceOptions opts,
) {
  final plan = resolveSplice(base.length, insert.length, sampleRate, opts);
  final s0 = plan.s0, s1 = plan.s1, a0 = plan.a0;
  final insertLen = plan.insertLen, outLen = plan.outLen;
  final fStart = plan.fStart, fEnd = plan.fEnd;
  final gain = opts.gain;

  final out = Float32List(outLen);
  out.setRange(0, s0, base);

  final seg = insert.sublist(a0, a0 + insertLen);

  for (var i = 0; i < fStart; i++) {
    final w = (i + 1) / (fStart + 1);
    out[s0 - fStart + i] = base[s0 - fStart + i] * (1 - w) + seg[i] * gain * w;
  }
  for (var k = fStart; k < insertLen - fEnd; k++) {
    out[s0 + k] = seg[k] * gain;
  }
  for (var j = 0; j < fEnd; j++) {
    final w = (j + 1) / (fEnd + 1);
    out[s0 + insertLen - fEnd + j] =
        seg[insertLen - fEnd + j] * gain * (1 - w) + base[s1 + j] * w;
  }

  out.setRange(s0 + insertLen, outLen, base, s1);
  return out;
}

/// Encode des canaux en WAV 16 bits PCM (little-endian).
Uint8List encodeWav(List<Float32List> channels, int sampleRate) {
  final numChannels = channels.length;
  final numFrames = channels.isEmpty ? 0 : channels[0].length;
  final dataSize = numFrames * numChannels * 2;
  final buf = ByteData(44 + dataSize);
  void writeStr(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buf.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeStr(0, 'RIFF');
  buf.setUint32(4, 36 + dataSize, Endian.little);
  writeStr(8, 'WAVE');
  writeStr(12, 'fmt ');
  buf.setUint32(16, 16, Endian.little);
  buf.setUint16(20, 1, Endian.little); // PCM
  buf.setUint16(22, numChannels, Endian.little);
  buf.setUint32(24, sampleRate, Endian.little);
  buf.setUint32(28, sampleRate * numChannels * 2, Endian.little);
  buf.setUint16(32, numChannels * 2, Endian.little);
  buf.setUint16(34, 16, Endian.little);
  writeStr(36, 'data');
  buf.setUint32(40, dataSize, Endian.little);

  var offset = 44;
  for (var i = 0; i < numFrames; i++) {
    for (var c = 0; c < numChannels; c++) {
      final s = channels[c][i].clamp(-1.0, 1.0);
      buf.setInt16(
        offset,
        s < 0 ? (s * 0x8000).round() : (s * 0x7fff).round(),
        Endian.little,
      );
      offset += 2;
    }
  }
  return buf.buffer.asUint8List();
}

/// Vrai si [bytes] commence par un en-tête RIFF/WAVE.
bool isWav(Uint8List bytes) =>
    bytes.length >= 12 &&
    String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
    String.fromCharCodes(bytes.sublist(8, 12)) == 'WAVE';

/// Encapsule un flux PCM 16 bits brut (sans en-tête — ce que produit le plugin
/// `record` sur Android avec AudioEncoder.pcm16bits) dans un WAV valide.
Uint8List pcm16ToWav(Uint8List pcm, int sampleRate, int numChannels) {
  final numFrames = pcm.length ~/ (2 * numChannels);
  final channels = List<Float32List>.generate(
    numChannels,
    (c) => Float32List(numFrames),
  );
  final view = ByteData.sublistView(pcm);
  for (var i = 0; i < numFrames; i++) {
    for (var c = 0; c < numChannels; c++) {
      channels[c][i] = view.getInt16((i * numChannels + c) * 2, Endian.little) / 0x8000;
    }
  }
  return encodeWav(channels, sampleRate);
}

class WavData {
  final int sampleRate;
  final int numChannels;
  final List<Float32List> channels;
  const WavData(this.sampleRate, this.numChannels, this.channels);
  int get frameCount => channels.isEmpty ? 0 : channels[0].length;
}

/// Décode un WAV PCM 16 bits (ou float32) — typiquement produit par ffmpeg
/// (`-f wav -acodec pcm_s16le`) à partir d'un fichier audio quelconque.
WavData decodeWav(Uint8List bytes) {
  if (bytes.length < 44) {
    throw ArgumentError('Fichier WAV trop court.');
  }
  final buf = ByteData.sublistView(bytes);
  String readStr(int offset, int len) =>
      String.fromCharCodes(bytes.sublist(offset, offset + len));

  if (readStr(0, 4) != 'RIFF' || readStr(8, 4) != 'WAVE') {
    throw ArgumentError('Pas un fichier RIFF/WAVE.');
  }

  int? audioFormat;
  int? numChannels;
  int? sampleRate;
  int? bitsPerSample;
  Uint8List? data;

  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final id = readStr(offset, 4);
    final size = buf.getUint32(offset + 4, Endian.little);
    final body = offset + 8;
    if (id == 'fmt ') {
      audioFormat = buf.getUint16(body, Endian.little);
      numChannels = buf.getUint16(body + 2, Endian.little);
      sampleRate = buf.getUint32(body + 4, Endian.little);
      bitsPerSample = buf.getUint16(body + 14, Endian.little);
    } else if (id == 'data') {
      data = bytes.sublist(body, math.min(body + size, bytes.length));
    }
    offset = body + size + (size.isOdd ? 1 : 0);
  }

  if (data == null || numChannels == null || sampleRate == null) {
    throw ArgumentError('WAV incomplet (fmt/data manquants).');
  }
  final format = audioFormat ?? 1;
  final bits = bitsPerSample ?? 16;
  if (format != 1 && format != 3) {
    throw ArgumentError('Format WAV non supporté (PCM ou float32 requis).');
  }

  final bytesPerSample = bits ~/ 8;
  final frameSize = bytesPerSample * numChannels;
  final frameCount = data.length ~/ frameSize;
  final dataView = ByteData.sublistView(data);
  final channels = List.generate(numChannels, (_) => Float32List(frameCount));

  for (var i = 0; i < frameCount; i++) {
    for (var c = 0; c < numChannels; c++) {
      final p = (i * numChannels + c) * bytesPerSample;
      double v;
      if (format == 3 && bits == 32) {
        v = dataView.getFloat32(p, Endian.little);
      } else if (bits == 16) {
        v = dataView.getInt16(p, Endian.little) / 0x8000;
      } else if (bits == 8) {
        v = (dataView.getUint8(p) - 128) / 128;
      } else {
        throw ArgumentError('Profondeur $bits bits non supportée.');
      }
      channels[c][i] = v;
    }
  }
  return WavData(sampleRate, numChannels, channels);
}
