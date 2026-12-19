// ---------------------------------------------------------------------------
// Écran /mix/:projectId — éditeur de mix multipiste (V1) :
// pistes empilées, clips déplaçables (drag) / éditables (tap), fader volume +
// pan, mute/solo, aperçu du rendu, publication en sous-version du morceau.
// ---------------------------------------------------------------------------

import 'dart:io';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/audio_edit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/states.dart';
import '../../core/mix.dart';
import '../../core/track_upload.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_providers.dart';
import '../tracks/track_model.dart';
import '../tracks/tracks_list_screen.dart';
import '../tracks/tracks_repository.dart';
import 'mix_repository.dart';

const double _pxPerSec = 30;

class MixScreen extends ConsumerStatefulWidget {
  final String projectId;
  const MixScreen({super.key, required this.projectId});

  @override
  ConsumerState<MixScreen> createState() => _MixScreenState();
}

class _MixScreenState extends ConsumerState<MixScreen> {
  final _repo = MixRepository();
  MixProject? _project;
  String? _error;
  bool _busy = false;
  String? _selectedTrackId;
  final Map<String, WavData> _wavCache = {};
  final _player = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await _repo.fetch(widget.projectId);
      if (mounted) setState(() => _project = p);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Track? get _sourceTrack {
    final tracks = ref.read(tracksProvider).valueOrNull ?? [];
    return _project == null
        ? null
        : tracks.where((t) => t.id == _project!.trackId).firstOrNull;
  }

  double get _totalSec {
    var max = 10.0;
    for (final t in _project?.tracks ?? []) {
      for (final c in t.clips) {
        final end = c.startSec + _clipDur(c);
        if (end > max) max = end;
      }
    }
    return max;
  }

  double _clipDur(MixClipRow c) {
    final src = c.sourceTrackId == null
        ? null
        : (ref.read(tracksProvider).valueOrNull ?? [])
            .where((t) => t.id == c.sourceTrackId)
            .firstOrNull;
    final d = src?.duration;
    if (d == null || d <= 0) return 60;
    return (d - c.offsetSec).clamp(0.1, double.infinity);
  }

  Future<WavData> _decodeSource(String fileUrl, String trackId) async {
    final cached = _wavCache[trackId];
    if (cached != null) return cached;
    final dir = await getTemporaryDirectory();
    final bytes = await TracksRepository().downloadBytes(fileUrl);
    final inPath = '${dir.path}/mix-in-$trackId.bin';
    final outPath = '${dir.path}/mix-in-$trackId.wav';
    await File(inPath).writeAsBytes(bytes);
    final session = await FFmpegKit.execute(
      '-y -i "$inPath" -ar 44100 -ac 1 "$outPath"',
    );
    final rc = await session.getReturnCode();
    if (!ReturnCode.isSuccess(rc)) {
      throw Exception('Décodage ffmpeg en échec ($rc).');
    }
    final wav = decodeWav(await File(outPath).readAsBytes());
    _wavCache[trackId] = wav;
    return wav;
  }

  Future<Uint8List> _render() async {
    final inputs = <MixTrackInput>[];
    for (final t in _project!.tracks) {
      final clips = <MixClipInput>[];
      for (final c in t.clips) {
        if (c.sourceTrackId == null || c.fileUrl == null) continue;
        final src = await _decodeSource(c.fileUrl!, c.sourceTrackId!);
        clips.add(
          MixClipInput(
            source: src,
            startSec: c.startSec,
            offsetSec: c.offsetSec,
            fadeIn: c.fadeIn,
            fadeOut: c.fadeOut,
          ),
        );
      }
      inputs.add(
        MixTrackInput(
          label: t.label,
          clips: clips,
          muted: t.muted,
          solo: t.solo,
          volume: t.volume,
          pan: t.pan,
          volumeAutomation: t.volumeAutomation,
          panAutomation: t.panAutomation,
          fx: t.fx,
        ),
      );
    }
    return mixToWav(inputs, 44100);
  }

  Future<void> _preview() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final wav = await _render();
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/mix-preview-${_project!.id}.wav';
      await File(path).writeAsBytes(wav);
      await _player.setFilePath(path);
      await _player.play();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() async {
    final track = _sourceTrack;
    if (track == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final wav = await _render();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/mix-${_project!.id}.wav');
      await file.writeAsBytes(wav);
      final err = await uploadTrack(
        TrackUploadMeta(
          file: file,
          fileName: 'mix-${_project!.name.replaceAll(RegExp(r'[^\w-]+'), '-')}.wav',
          contentType: 'audio/wav',
          title: track.title,
          recordingDate: DateTime.now().toIso8601String().substring(0, 10),
          status: 'in_progress',
          versionLabel: 'Mix — ${_project!.name}',
          duration: wav.length > 44
              ? (wav.length - 44) / (44100 * 2 * 2)
              : null,
        ),
      );
      if (err != null) throw Exception(err);
      ref.invalidate(tracksProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Mix publié comme nouvelle version.')),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addTrack() async {
    final p = _project!;
    final label = await showDialog<String>(
      context: context,
      builder: (context) {
        final c = TextEditingController(text: 'Piste ${p.tracks.length + 1}');
        return AlertDialog(
          title: const Text('Nouvelle piste'),
          content: TextField(
            controller: c,
            decoration: const InputDecoration(labelText: 'Nom de la piste'),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, c.text.trim()),
              child: const Text('Ajouter'),
            ),
          ],
        );
      },
    );
    if (label == null || label.isEmpty) return;
    await _repo.addTrack(
      projectId: p.id,
      label: label,
      order: p.tracks.length,
    );
    await _load();
  }

  Future<void> _addClip(MixTrackRow track) async {
    final src = _sourceTrack;
    if (src == null) return;
    final all = ref.read(tracksProvider).valueOrNull ?? [];
    final versions = all.where((t) => t.title == src.title).toList();
    if (versions.isEmpty) return;
    final picked = await showDialog<Track>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Ajouter un clip depuis une version'),
        children: [
          for (final v in versions)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, v),
              child: Text(
                '${v.versionLabel ?? 'v'} — ${v.recordingDate}'
                '${v.duration != null ? ' (${v.duration!.toStringAsFixed(0)}s)' : ''}',
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    final start = track.clips.isEmpty
        ? 0.0
        : track.clips
              .map((c) => c.startSec + _clipDur(c))
              .reduce((a, b) => a > b ? a : b);
    final clip = MixClipRow(
      id: '',
      trackId: track.id,
      sourceTrackId: picked.id,
      fileUrl: picked.fileUrl,
      startSec: start,
    );
    clip.id = await _repo.addClip(clip);
    await _load();
  }

  Future<void> _editClip(MixTrackRow track, MixClipRow clip) async {
    final startC = TextEditingController(text: clip.startSec.toStringAsFixed(1));
    final offsetC = TextEditingController(text: clip.offsetSec.toStringAsFixed(1));
    final fadeInC = TextEditingController(text: clip.fadeIn.toStringAsFixed(2));
    final fadeOutC = TextEditingController(text: clip.fadeOut.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clip'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: startC,
              decoration: const InputDecoration(labelText: 'Début (s)'),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: offsetC,
              decoration: const InputDecoration(labelText: 'Offset source (s) — crop'),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: fadeInC,
              decoration: const InputDecoration(labelText: 'Fondu in (s)'),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: fadeOutC,
              decoration: const InputDecoration(labelText: 'Fondu out (s)'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await _repo.deleteClip(clip.id);
              if (context.mounted) Navigator.pop(context, true);
            },
            child: Text('Supprimer', style: TextStyle(color: AppColors.error)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    clip.startSec = double.tryParse(startC.text) ?? clip.startSec;
    clip.offsetSec = double.tryParse(offsetC.text) ?? clip.offsetSec;
    clip.fadeIn = double.tryParse(fadeInC.text) ?? clip.fadeIn;
    clip.fadeOut = double.tryParse(fadeOutC.text) ?? clip.fadeOut;
    if (clip.startSec < 0) clip.startSec = 0;
    await _repo.saveClip(clip);
    await _load();
  }

  Future<void> _saveTrack(MixTrackRow t) async {
    await _repo.saveTrack(t);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = _project;
    return Scaffold(
      appBar: AppBar(
        title: Text(p == null ? 'Mix' : 'Mix · ${p.name}'),
        actions: [
          IconButton(
            tooltip: 'Écouter le mix',
            onPressed: _busy || p == null ? null : _preview,
            icon: const Icon(Icons.play_circle),
          ),
          IconButton(
            tooltip: 'Publier comme version du morceau',
            onPressed: _busy || p == null ? null : _publish,
            icon: const Icon(Icons.cloud_upload),
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!, style: const TextStyle(color: Colors.red)))
          : p == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    if (_busy) const LinearProgressIndicator(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          FilledButton.icon(
                            onPressed: _addTrack,
                            icon: const Icon(Icons.add),
                            label: const Text('Piste'),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${p.tracks.length} piste(s) · ${p.tracks.fold<int>(0, (n, t) => n + t.clips.length)} clip(s)',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: 130 + _totalSec * _pxPerSec,
                          child: ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: p.tracks.length,
                            itemBuilder: (context, i) {
                              final t = p.tracks[i];
                              final selected = _selectedTrackId == t.id;
                              return Container(
                                height: 64,
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: Theme.of(context).dividerColor,
                                    ),
                                  ),
                                  color: selected
                                      ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                      : null,
                                ),
                                child: Row(
                                  children: [
                                    GestureDetector(
                                      onTap: () => setState(
                                        () => _selectedTrackId = t.id,
                                      ),
                                      child: SizedBox(
                                        width: 122,
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                t.label,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              Row(
                                                children: [
                                                  GestureDetector(
                                                    onTap: () {
                                                      t.muted = !t.muted;
                                                      _saveTrack(t);
                                                    },
                                                    child: Icon(
                                                      Icons.volume_off,
                                                      size: 16,
                                                      color: t.muted
                                                          ? Theme.of(context)
                                                                .colorScheme
                                                                .primary
                                                          : null,
                                                    ),
                                                  ),
                                                  GestureDetector(
                                                    onTap: () {
                                                      t.solo = !t.solo;
                                                      _saveTrack(t);
                                                    },
                                                    child: Icon(
                                                      Icons.star,
                                                      size: 16,
                                                      color: t.solo
                                                          ? AppColors.primary
                                                          : null,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Stack(
                                        children: [
                                          for (final c in t.clips)
                                            Positioned(
                                              left: c.startSec * _pxPerSec,
                                              top: 8,
                                              child: GestureDetector(
                                                onTap: () => _editClip(t, c),
                                                onPanUpdate: (d) {
                                                  setState(() {
                                                    c.startSec =
                                                        (c.startSec +
                                                                d.delta.dx /
                                                                    _pxPerSec)
                                                            .clamp(0, 1e9);
                                                  });
                                                },
                                                onPanEnd: (_) => _repo
                                                    .saveClip(c)
                                                    .then((_) => _load()),
                                                child: Container(
                                                  width:
                                                      (_clipDur(c) * _pxPerSec)
                                                          .clamp(24, 1e9),
                                                  height: 48,
                                                  decoration: BoxDecoration(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .secondaryContainer,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                    border: Border.all(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .secondary,
                                                    ),
                                                  ),
                                                  padding: const EdgeInsets.all(4),
                                                  child: Text(
                                                    '${c.startSec.toStringAsFixed(1)}s',
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    // Panneau de la piste sélectionnée : volume / pan / +clip
                    if (_selectedTrackId != null)
                      Builder(
                        builder: (context) {
                          final t = p.tracks
                              .where((x) => x.id == _selectedTrackId)
                              .firstOrNull;
                          if (t == null) return const SizedBox.shrink();
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: Theme.of(context).dividerColor,
                                ),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text('Volume'),
                                          Slider(
                                            value: t.volume.clamp(0, 1),
                                            min: 0,
                                            max: 1,
                                            onChanged: (v) => setState(
                                              () => t.volume = v,
                                            ),
                                            onChangeEnd: (_) => _saveTrack(t),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text('Pan (G/D)'),
                                          Slider(
                                            value: t.pan.clamp(-1, 1),
                                            min: -1,
                                            max: 1,
                                            onChanged: (v) => setState(
                                              () => t.pan = v,
                                            ),
                                            onChangeEnd: (_) => _saveTrack(t),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                // EQ 3 bandes + passe-haut (M2)
                                Builder(
                                  builder: (ctx) {
                                    final l10n = AppLocalizations.of(ctx);
                                    Widget band(
                                      String label,
                                      double value,
                                      double Function(TrackFx) get,
                                      TrackFx Function(TrackFx, double) set,
                                    ) {
                                      return Row(
                                        children: [
                                          SizedBox(
                                            width: 64,
                                            child: Text(
                                              label,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Slider(
                                              value: value.clamp(-12, 12),
                                              min: -12,
                                              max: 12,
                                              divisions: 24,
                                              onChanged: (v) => setState(
                                                () => t.fx = set(t.fx, v),
                                              ),
                                              onChangeEnd: (_) =>
                                                  _repo.saveFx(t.id, t.fx),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 44,
                                            child: Text(
                                              '${value.round()} dB',
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    }

                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              l10n.mixEq,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const Spacer(),
                                            Text(
                                              l10n.mixHighpass,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                            Switch(
                                              value: t.fx.highPassHz > 0,
                                              onChanged: (v) {
                                                setState(() {
                                                  t.fx = TrackFx(
                                                    lowDb: t.fx.lowDb,
                                                    midDb: t.fx.midDb,
                                                    highDb: t.fx.highDb,
                                                    highPassHz: v ? 200 : 0,
                                                  );
                                                });
                                                _repo.saveFx(t.id, t.fx);
                                              },
                                            ),
                                          ],
                                        ),
                                        band(
                                          l10n.mixLow,
                                          t.fx.lowDb,
                                          (f) => f.lowDb,
                                          (f, v) => TrackFx(
                                            lowDb: v,
                                            midDb: f.midDb,
                                            highDb: f.highDb,
                                            highPassHz: f.highPassHz,
                                          ),
                                        ),
                                        band(
                                          l10n.mixMid,
                                          t.fx.midDb,
                                          (f) => f.midDb,
                                          (f, v) => TrackFx(
                                            lowDb: f.lowDb,
                                            midDb: v,
                                            highDb: f.highDb,
                                            highPassHz: f.highPassHz,
                                          ),
                                        ),
                                        band(
                                          l10n.mixHigh,
                                          t.fx.highDb,
                                          (f) => f.highDb,
                                          (f, v) => TrackFx(
                                            lowDb: f.lowDb,
                                            midDb: f.midDb,
                                            highDb: v,
                                            highPassHz: f.highPassHz,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                Row(
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _addClip(t),
                                      icon: const Icon(Icons.add_box),
                                      label: const Text('Clip depuis une version'),
                                    ),
                                    const Spacer(),
                                    TextButton(
                                      onPressed: () async {
                                        await _repo.deleteTrack(t.id);
                                        if (mounted) {
                                          setState(
                                            () => _selectedTrackId = null,
                                          );
                                        }
                                        await _load();
                                      },
                                      child: const Text(
                                        'Supprimer la piste',
                                        style: const TextStyle(color: AppColors.error),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
    );
  }
}
