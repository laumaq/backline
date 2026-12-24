// ---------------------------------------------------------------------------
// Partitions (PDF/images) : liste realtime (avec morceau lié), upload vers le
// bucket privé "partitions" (URL signée) + ligne en base, suppression,
// URL signée de lecture. track_id null = partition sans audio.
// ---------------------------------------------------------------------------

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/format.dart';
import '../../core/group_scope.dart';
import '../../core/supabase.dart';

class Partition {
  final String id;
  final String? trackId;
  final String title;
  final String fileUrl;
  final List<String> tags;
  final String createdAt;
  final String? trackTitle;
  const Partition({
    required this.id,
    this.trackId,
    required this.title,
    required this.fileUrl,
    this.tags = const [],
    required this.createdAt,
    this.trackTitle,
  });
  factory Partition.fromJson(Map<String, dynamic> j) => Partition(
    id: j['id'] as String,
    trackId: j['track_id'] as String?,
    title: j['title'] as String,
    fileUrl: j['file_url'] as String,
    tags: ((j['tags'] as List?) ?? []).map((t) => t as String).toList(),
    createdAt: j['created_at'] as String,
    trackTitle: (j['track'] as Map?)?['title'] as String?,
  );
}

class PartitionsRepository {
  Future<List<Partition>> fetch() async {
    final rows = await supabase
        .from('partitions')
        .select('*, track:tracks!partitions_track_id_fkey(title)')
        .eq('group_id', await currentGroupId())
        .order('created_at', ascending: false);
    return (rows as List)
        .map((r) => Partition.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Stream<List<Partition>> watch() {
    final controller = StreamController<List<Partition>>();
    RealtimeChannel? channel;
    controller.onListen = () async {
      controller.add(await fetch());
      channel = supabase
          .channel('partitions')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'partitions',
            callback: (_) async {
              if (!controller.isClosed) controller.add(await fetch());
            },
          )
          .subscribe();
    };
    controller.onCancel = () {
      final c = channel;
      if (c != null) supabase.removeChannel(c);
    };
    return controller.stream;
  }

  /// Upload le fichier vers le bucket "partitions" puis insère la ligne.
  /// Retourne null si OK, sinon le message d'erreur.
  Future<String?> upload({
    required File file,
    required String title,
    String? trackId,
    List<String> tags = const [],
    String? uploadedBy,
  }) async {
    final path =
        '${slugify(title)}/${_uuidV4()}-${slugify(p.basename(file.path))}';
    try {
      final signed = await supabase.storage
          .from('partitions')
          .createSignedUploadUrl(path);
      await supabase.storage
          .from('partitions')
          .uploadToSignedUrl(signed.path, signed.token, file);
    } catch (e) {
      return 'Échec de l’envoi du fichier : $e';
    }
    try {
      await supabase.from('partitions').insert(await withGroupId({
        'track_id': trackId,
        'title': title,
        'file_url': path,
        'tags': tags,
        'uploaded_by': uploadedBy,
      }));
    } catch (e) {
      return 'Fichier envoyé mais ligne non créée : $e';
    }
    return null;
  }

  Future<void> remove(Partition p) async {
    try {
      await supabase.storage.from('partitions').remove([p.fileUrl]);
    } catch (_) {}
    await supabase.from('partitions').delete().eq('id', p.id);
  }

  Future<String> signedUrl(String fileUrl) async {
    final signed = await supabase.storage
        .from('partitions')
        .createSignedUrl(fileUrl, 3600);
    return signed;
  }

  static String _uuidV4() {
    final rnd = Random.secure();
    final b = List<int>.generate(16, (_) => rnd.nextInt(256));
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}'
        '-${h.substring(16, 20)}-${h.substring(20)}';
  }
}
