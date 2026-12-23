// ---------------------------------------------------------------------------
// Upload d'un fichier audio vers le bucket privé "tracks" (URL signée) puis
// insertion de la ligne dans "tracks" — miroir de src/lib/trackUpload.ts
// côté web (mêmes champs, même libellé de version).
// ---------------------------------------------------------------------------

import 'dart:io';
import 'dart:math';

import 'format.dart';
import 'group_scope.dart';
import 'supabase.dart';

class TrackUploadMeta {
  final File file;
  final String fileName;
  final String contentType;
  final String title;
  final String recordingDate;
  final String status;
  final String? versionLabel;
  final double? duration;
  final double? tempoBpm;
  final double offsetSec;
  final int beatsPerBar;
  final List<Map<String, dynamic>> structure;

  const TrackUploadMeta({
    required this.file,
    required this.fileName,
    required this.contentType,
    required this.title,
    required this.recordingDate,
    required this.status,
    this.versionLabel,
    this.duration,
    this.tempoBpm,
    this.offsetSec = 0,
    this.beatsPerBar = 4,
    this.structure = const [],
  });
}

String _uuidV4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}'
      '-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Envoie le fichier (retourne null) ou l'erreur (String).
Future<String?> uploadTrack(TrackUploadMeta meta) async {
  final path = '${slugify(meta.title)}/${_uuidV4()}-${slugify(meta.fileName)}';

  try {
    final signed = await supabase.storage
        .from('tracks')
        .createSignedUploadUrl(path);
    await supabase.storage
        .from('tracks')
        .uploadToSignedUrl(signed.path, signed.token, meta.file);
  } catch (e) {
    return "Échec de l'envoi du fichier : $e";
  }

  try {
    await supabase.from('tracks').insert(await withGroupId({
      'title': meta.title,
      'recording_date': meta.recordingDate,
      'file_url': path,
      'status': meta.status,
      'version_label': meta.versionLabel?.trim().isEmpty ?? true
          ? null
          : meta.versionLabel!.trim(),
      'duration': meta.duration != null && meta.duration!.isFinite
          ? meta.duration
          : null,
      'tempo_bpm': meta.tempoBpm,
      'offset_sec': meta.offsetSec,
      'beats_per_bar': meta.beatsPerBar,
      'structure': meta.structure,
    }));
  } catch (e) {
    return "Fichier envoyé mais erreur base de données : $e";
  }
  return null;
}
