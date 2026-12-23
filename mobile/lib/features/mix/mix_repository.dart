// ---------------------------------------------------------------------------
// Mix multipiste : projets (mix_projects) + pistes (mix_tracks) + clips
// (mix_clips) + automation (mix_automation), persistance Supabase.
// ---------------------------------------------------------------------------

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/mix.dart';
import '../../core/supabase.dart';

class MixClipRow {
  String id;
  final String trackId;
  final String? sourceTrackId;
  final String? fileUrl;
  double startSec;
  double offsetSec;
  double fadeIn;
  double fadeOut;
  MixClipRow({
    required this.id,
    required this.trackId,
    this.sourceTrackId,
    this.fileUrl,
    this.startSec = 0,
    this.offsetSec = 0,
    this.fadeIn = 0,
    this.fadeOut = 0,
  });
  factory MixClipRow.fromJson(Map<String, dynamic> j) => MixClipRow(
    id: j['id'] as String,
    trackId: j['track_id'] as String,
    sourceTrackId: j['source_track_id'] as String?,
    fileUrl: j['file_url'] as String?,
    startSec: (j['start_sec'] as num).toDouble(),
    offsetSec: (j['offset_sec'] as num).toDouble(),
    fadeIn: (j['fade_in'] as num).toDouble(),
    fadeOut: (j['fade_out'] as num).toDouble(),
  );
  Map<String, dynamic> toDb() => {
    'id': id,
    'track_id': trackId,
    'source_track_id': sourceTrackId,
    'file_url': fileUrl,
    'start_sec': startSec,
    'offset_sec': offsetSec,
    'fade_in': fadeIn,
    'fade_out': fadeOut,
  };
}

class MixTrackRow {
  final String id;
  final String projectId;
  String label;
  int order;
  bool muted;
  bool solo;
  double volume;
  double pan;
  List<MixClipRow> clips;
  List<AutomationPoint> volumeAutomation;
  List<AutomationPoint> panAutomation;
  TrackFx fx;
  MixTrackRow({
    required this.id,
    required this.projectId,
    required this.label,
    required this.order,
    this.muted = false,
    this.solo = false,
    this.volume = 1.0,
    this.pan = 0.0,
    this.clips = const [],
    this.volumeAutomation = const [],
    this.panAutomation = const [],
    this.fx = const TrackFx(),
  });
  factory MixTrackRow.fromJson(Map<String, dynamic> j) {
    final clips = ((j['clips'] as List?) ?? [])
        .map((c) => MixClipRow.fromJson(c as Map<String, dynamic>))
        .toList();
    clips.sort((a, b) => a.startSec.compareTo(b.startSec));
    final volAuto = <AutomationPoint>[];
    final panAuto = <AutomationPoint>[];
    for (final a in (j['auto'] as List? ?? [])) {
      final p = AutomationPoint(
        (a['t_sec'] as num).toDouble(),
        (a['value'] as num).toDouble(),
      );
      if (a['param'] == 'pan') {
        panAuto.add(p);
      } else {
        volAuto.add(p);
      }
    }
    final fxRow = j['fx'] as Map<String, dynamic>?;
    return MixTrackRow(
      id: j['id'] as String,
      projectId: j['project_id'] as String,
      label: j['label'] as String,
      order: j['order'] as int,
      muted: j['muted'] as bool,
      solo: j['solo'] as bool,
      volume: (j['volume'] as num).toDouble(),
      pan: (j['pan'] as num).toDouble(),
      clips: clips,
      volumeAutomation: volAuto,
      panAutomation: panAuto,
      fx: fxRow != null && fxRow['params'] != null
          ? TrackFx.fromDb((fxRow['params'] as Map).cast<String, dynamic>())
          : const TrackFx(),
    );
  }
  Map<String, dynamic> toDb() => {
    'id': id,
    'project_id': projectId,
    'label': label,
    'order': order,
    'muted': muted,
    'solo': solo,
    'volume': volume,
    'pan': pan,
  };
}

class MixProject {
  final String id;
  final String trackId;
  String name;
  List<MixTrackRow> tracks;
  MixProject({
    required this.id,
    required this.trackId,
    required this.name,
    this.tracks = const [],
  });
}

class MixRepository {
  static const _projectSelect = 'id, track_id, name, '
      'tracks:mix_tracks(*, clips:mix_clips(*), auto:mix_automation(*), '
      'fx:mix_fx(params))';

  Future<MixProject> fetch(String projectId) async {
    final row = await supabase
        .from('mix_projects')
        .select(_projectSelect)
        .eq('id', projectId)
        .single();
    final p = MixProject(
      id: row['id'] as String,
      trackId: row['track_id'] as String,
      name: row['name'] as String,
    );
    final tracks = ((row['tracks'] as List?) ?? [])
        .map((t) => MixTrackRow.fromJson(t as Map<String, dynamic>))
        .toList();
    tracks.sort((a, b) => a.order.compareTo(b.order));
    p.tracks = tracks;
    return p;
  }

  /// Re-fetch complet (les canaux realtime des 3 tables appellent ceci).
  Future<List<MixProject>> fetchProjectsForTrack(String trackId) async {
    final rows = await supabase
        .from('mix_projects')
        .select('id, track_id, name')
        .eq('track_id', trackId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map(
          (r) => MixProject(
            id: r['id'] as String,
            trackId: r['track_id'] as String,
            name: r['name'] as String,
          ),
        )
        .toList();
  }

  Future<String> createProject({
    required String trackId,
    required String name,
    required String authorId,
  }) async {
    final row = await supabase
        .from('mix_projects')
        .insert(await withGroupId({
          'track_id': trackId,
          'name': name,
          'author_id': authorId,
        }))
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<String> addTrack({
    required String projectId,
    required String label,
    required int order,
  }) async {
    final row = await supabase
        .from('mix_tracks')
        .insert(await withGroupId({
          'project_id': projectId,
          'label': label,
          'order': order,
        }))
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<void> saveTrack(MixTrackRow t) async =>
      supabase.from('mix_tracks').upsert(await withGroupId(t.toDb()));

  Future<void> deleteTrack(String id) =>
      supabase.from('mix_tracks').delete().eq('id', id);

  Future<String> addClip(MixClipRow c) async {
    final row = await supabase
        .from('mix_clips')
        .insert(await withGroupId({
          'track_id': c.trackId,
          'source_track_id': c.sourceTrackId,
          'file_url': c.fileUrl,
          'start_sec': c.startSec,
          'offset_sec': c.offsetSec,
          'fade_in': c.fadeIn,
          'fade_out': c.fadeOut,
        }))
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<void> saveClip(MixClipRow c) async =>
      supabase.from('mix_clips').upsert(await withGroupId(c.toDb()));

  Future<void> deleteClip(String id) =>
      supabase.from('mix_clips').delete().eq('id', id);

  Future<void> saveFx(String trackId, TrackFx fx) async => supabase
      .from('mix_fx')
      .upsert(await withGroupId({'track_id': trackId, 'params': fx.toDb()}));

  Future<void> saveAutomation({
    required String trackId,
    required String param,
    required List<AutomationPoint> points,
  }) async {
    await supabase
        .from('mix_automation')
        .delete()
        .eq('track_id', trackId)
        .eq('param', param);
    if (points.isNotEmpty) {
      await supabase.from('mix_automation').insert(await withGroupIdAll([
        for (final p in points)
          {'track_id': trackId, 'param': param, 't_sec': p.tSec, 'value': p.value},
      ]));
    }
  }
}
