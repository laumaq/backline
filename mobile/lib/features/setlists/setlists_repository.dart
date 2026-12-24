// ---------------------------------------------------------------------------
// Setlists (miroir web /setlists) : liste, détail, réordonnancement, ajout.
// ---------------------------------------------------------------------------

import '../../core/group_scope.dart';
import '../../core/supabase.dart';
import '../tracks/track_model.dart';

class Setlist {
  final String id;
  final String name;
  final String createdAt;
  const Setlist({
    required this.id,
    required this.name,
    required this.createdAt,
  });
  factory Setlist.fromJson(Map<String, dynamic> j) => Setlist(
    id: j['id'] as String,
    name: j['name'] as String,
    createdAt: j['created_at'] as String,
  );
}

class SetlistItem {
  final String id;
  final String setlistId;
  final String trackId;
  final int position;
  final String? notes;
  final String? keySignature;
  final int? capo;
  final Track? track;
  const SetlistItem({
    required this.id,
    required this.setlistId,
    required this.trackId,
    required this.position,
    this.notes,
    this.keySignature,
    this.capo,
    this.track,
  });
  factory SetlistItem.fromJson(Map<String, dynamic> j) {
    final t = j['track'] as Map<String, dynamic>?;
    return SetlistItem(
      id: j['id'] as String,
      setlistId: j['setlist_id'] as String,
      trackId: j['track_id'] as String,
      position: (j['position'] as num).toInt(),
      notes: j['notes'] as String?,
      keySignature: j['key_signature'] as String?,
      capo: (j['capo'] as num?)?.toInt(),
      track: t == null ? null : Track.fromJson(t),
    );
  }
}

class SetlistsRepository {
  static const _itemSelect = '''id, setlist_id, track_id, position, notes,
      key_signature, capo,
      track:tracks!setlist_items_track_id_fkey(id, title, recording_date,
        file_url, status, version_label, duration, tempo_bpm)''';

  Future<List<Setlist>> fetchAll() async {
    final rows = await supabase
        .from('setlists')
        .select('id, name, created_at')
        .eq('group_id', await currentGroupId())
        .order('created_at', ascending: false);
    return (rows as List)
        .map((r) => Setlist.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<String> create(String name) async {
    final row = await supabase
        .from('setlists')
        .insert(await withGroupId({'name': name}))
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<List<SetlistItem>> fetchItems(String setlistId) async {
    final rows = await supabase
        .from('setlist_items')
        .select(_itemSelect)
        .eq('setlist_id', setlistId)
        .order('position', ascending: true);
    return (rows as List)
        .map((r) => SetlistItem.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// Dernières versions de chaque titre, non encore dans la setlist.
  Future<List<Track>> addableTracks(String setlistId, List<Track> all) async {
    final items = await fetchItems(setlistId);
    final used = items.map((i) => i.trackId).toSet();
    final latest = <String, Track>{};
    for (final t in all) {
      final cur = latest[t.title];
      if (cur == null || t.date.isAfter(cur.date)) latest[t.title] = t;
    }
    return latest.values.where((t) => !used.contains(t.id)).toList()
      ..sort((a, b) => a.title.compareTo(b.title));
  }

  Future<void> addItem(String setlistId, String trackId, int position) async {
    await supabase.from('setlist_items').insert(await withGroupId({
      'setlist_id': setlistId,
      'track_id': trackId,
      'position': position,
    }));
  }

  Future<void> removeItem(String itemId) =>
      supabase.from('setlist_items').delete().eq('id', itemId);

  Future<void> updateNotes(String itemId, String? notes) =>
      supabase.from('setlist_items').update({'notes': notes}).eq('id', itemId);

  Future<void> updateMeta(String itemId, {String? keySignature, int? capo}) =>
      supabase
          .from('setlist_items')
          .update({'key_signature': keySignature, 'capo': capo})
          .eq('id', itemId);

  /// Persiste l'ordre complet après réordonnancement.
  Future<void> persistOrder(List<SetlistItem> ordered) async {
    await Future.wait(
      ordered.map(
        (it) => supabase
            .from('setlist_items')
            .update({'position': it.position})
            .eq('id', it.id),
      ),
    );
  }
}
