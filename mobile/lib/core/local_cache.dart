// Cache local des fichiers audio : quand l'option « télécharger en local »
// est active (/settings), les morceaux sont téléchargés une fois dans le
// répertoire de l'app puis lus depuis le disque (plus de streaming répété).

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../features/tracks/tracks_repository.dart';
import 'settings.dart';

/// Répertoire du cache audio local.
Future<Directory> _cacheDir() async {
  final dir = await getApplicationDocumentsDirectory();
  final cache = Directory('${dir.path}/audio_cache');
  if (!await cache.exists()) await cache.create(recursive: true);
  return cache;
}

/// Nom de fichier de cache dérivé du fileUrl (stable, sans caractères spéciaux).
String _cacheName(String fileUrl) {
  final base = fileUrl.split('/').last;
  final ext = base.contains('.') ? base.split('.').last : 'bin';
  return '${fileUrl.hashCode.abs().toRadixString(16)}.$ext';
}

/// Fichier local mis en cache pour ce fileUrl, s'il existe.
Future<File?> cachedAudioFile(String fileUrl) async {
  final f = File('${(await _cacheDir()).path}/${_cacheName(fileUrl)}');
  return await f.exists() ? f : null;
}

/// Résout un fileUrl en source lisible par le lecteur :
/// - option OFF : URL signée Supabase (streaming, comme avant) ;
/// - option ON : chemin de fichier local, téléchargé si absent du cache.
Future<String> resolvePlayable(String fileUrl) async {
  if (!localDownloadsEnabled.value) {
    return TracksRepository().signedUrl(fileUrl);
  }
  final cached = await cachedAudioFile(fileUrl);
  if (cached != null) return cached.path;
  final bytes = await TracksRepository().downloadBytes(fileUrl);
  final f = File('${(await _cacheDir()).path}/${_cacheName(fileUrl)}');
  await f.writeAsBytes(bytes, flush: true);
  return f.path;
}

/// Taille totale du cache audio local (octets).
Future<int> audioCacheSize() async {
  final dir = await _cacheDir();
  var total = 0;
  if (await dir.exists()) {
    await for (final f in dir.list()) {
      if (f is File) total += await f.length();
    }
  }
  return total;
}

/// Vide le cache audio local. Retourne le nombre d'octets supprimés.
Future<int> clearAudioCache() async {
  final dir = await _cacheDir();
  var freed = 0;
  if (await dir.exists()) {
    await for (final f in dir.list()) {
      if (f is File) {
        freed += await f.length();
        await f.delete();
      }
    }
  }
  return freed;
}
