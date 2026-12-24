import 'dart:io';

import '../../core/group_scope.dart';
import '../../core/supabase.dart';
import 'track_model.dart';

class TracksRepository {
  Future<List<Track>> fetchAll() async {
    final rows = await supabase
        .from('tracks')
        .select(
          'id, title, recording_date, file_url, status, version_label, '
          'duration, tempo_bpm, offset_sec, beats_per_bar, structure, '
          'key_signature, capo, tags',
        )
        .eq('group_id', await currentGroupId())
        .order('recording_date', ascending: false);
    return (rows as List)
        .map((r) => Track.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// URL signée (1 h) avec repli sur l'URL publique si le bucket est public.
  Future<String> signedUrl(String fileUrl) async {
    final path = trackPath(fileUrl);
    try {
      return await supabase.storage.from('tracks').createSignedUrl(path, 3600);
    } catch (_) {
      return supabase.storage.from('tracks').getPublicUrl(path);
    }
  }

  /// Télécharge le fichier brut du bucket (pour le décodage côté édition).
  Future<List<int>> downloadBytes(String fileUrl) async {
    final path = trackPath(fileUrl);
    try {
      return await supabase.storage.from('tracks').download(path);
    } catch (_) {
      final url = supabase.storage.from('tracks').getPublicUrl(path);
      final client = HttpClient();
      try {
        final res = await client.getUrl(Uri.parse(url)).then((r) => r.close());
        final builder = BytesBuilder();
        await for (final chunk in res) {
          builder.add(chunk);
        }
        return builder.takeBytes();
      } finally {
        client.close();
      }
    }
  }

  /// Extrait le chemin dans le bucket "tracks" (accepte path brut ou URL complète).
  static String trackPath(String fileUrl) {
    var p = fileUrl;
    final uri = Uri.tryParse(fileUrl);
    if (uri != null && uri.hasScheme) {
      final parts = uri.pathSegments;
      final i = parts.indexOf('tracks');
      if (i >= 0 && i + 1 < parts.length) p = parts.sublist(i + 1).join('/');
    }
    try {
      return Uri.decodeComponent(p);
    } catch (_) {
      return p;
    }
  }

  /// Groupe les versions par titre, triées par date décroissante.
  static List<MapEntry<String, List<Track>>> groupByTitle(List<Track> tracks) {
    final map = <String, List<Track>>{};
    for (final t in tracks) {
      (map[t.title] ??= []).add(t);
    }
    for (final versions in map.values) {
      versions.sort((a, b) => b.date.compareTo(a.date));
    }
    final groups = map.entries.toList()
      ..sort((a, b) => b.value.first.date.compareTo(a.value.first.date));
    return groups;
  }
}
