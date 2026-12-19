// Écran /edit : remplacer une section (M.x–M.y) d'un morceau par un extrait
// d'un autre enregistrement, avec crossfade optionnel et égalisation RMS —
// miroir de la page web /edit. Le montage est un WAV 16 bits enregistré comme
// sous-version de l'enregistrement source.

import 'dart:io';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/states.dart';

import '../../core/audio_edit.dart';
import '../../core/format.dart';
import '../../core/tempo.dart';
import '../../core/track_upload.dart';
import '../tracks/track_model.dart';
import '../tracks/tracks_list_screen.dart';
import '../tracks/tracks_repository.dart';

const _statuses = [
  ('draft', 'Brouillon'),
  ('in_progress', 'En travail'),
  ('validated', 'Validé'),
  ('set_ready', 'Prêt pour le set'),
];

class EditScreen extends ConsumerStatefulWidget {
  final String? baseId;
  const EditScreen({super.key, this.baseId});

  @override
  ConsumerState<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends ConsumerState<EditScreen> {
  String? _baseId;
  String? _srcId;

  final _baseStartBar = TextEditingController(text: '1');
  final _baseEndBar = TextEditingController(text: '8');
  final _srcStartBar = TextEditingController(text: '1');
  final _srcEndBar = TextEditingController(text: '8');
  final _baseStartSec = TextEditingController(text: '0');
  final _baseEndSec = TextEditingController(text: '10');
  final _srcStartSec = TextEditingController(text: '0');
  final _srcEndSec = TextEditingController(text: '10');
  final _fade = TextEditingController(text: '0.1');

  bool _matchLevel = true;
  String _status = 'draft';
  bool _rendering = false;
  bool _busy = false;
  String? _error;
  String? _resultPath;
  double? _resultDuration;

  final _preview = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _baseId = widget.baseId;
  }

  @override
  void dispose() {
    for (final c in [
      _baseStartBar,
      _baseEndBar,
      _srcStartBar,
      _srcEndBar,
      _baseStartSec,
      _baseEndSec,
      _srcStartSec,
      _srcEndSec,
      _fade,
    ]) {
      c.dispose();
    }
    _preview.dispose();
    super.dispose();
  }

  /// Source effective : choix de l'utilisateur, sinon dernière version du
  /// même titre que la base.
  String? _effectiveSrcId(List<Track> list, Track? base) {
    if (_srcId != null) return _srcId;
    if (base == null) return null;
    final cands =
        list.where((t) => t.title == base.title && t.id != base.id).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return cands.isEmpty ? null : cands.first.id;
  }

  SecRange? _rangeOf(
    Track? track,
    String startBar,
    String endBar,
    String startSec,
    String endSec,
  ) {
    if (track == null) return null;
    if (track.hasTempo) {
      final s = int.tryParse(startBar);
      final e = int.tryParse(endBar);
      if (s == null || e == null || s < 1 || e < s) return null;
      return measureRangeToSeconds(
        s,
        e,
        track.tempoBpm!,
        offsetSec: track.offsetSec,
        beatsPerBar: track.beatsPerBar,
      );
    }
    final s = double.tryParse(startSec);
    final e = double.tryParse(endSec);
    if (s == null || e == null || s < 0 || e <= s) return null;
    return SecRange(s, e);
  }

  String _zoneLabel(
    Track? track,
    String startBar,
    String endBar,
    String startSec,
    String endSec,
  ) {
    if (track == null) return '';
    if (track.hasTempo) return 'M$startBar–M$endBar';
    return '${startSec}s–${endSec}s';
  }

  Future<WavData> _decode(Track t, Directory dir) async {
    final repo = TracksRepository();
    final bytes = await repo.downloadBytes(t.fileUrl);
    final inPath = '${dir.path}/edit-in-${t.id}.bin';
    final outPath = '${dir.path}/edit-in-${t.id}.wav';
    await File(inPath).writeAsBytes(bytes);
    final session = await FFmpegKit.execute(
      '-y -i "$inPath" -ar 44100 -ac 2 "$outPath"',
    );
    final rc = await session.getReturnCode();
    if (!ReturnCode.isSuccess(rc)) {
      throw Exception('Décodage ffmpeg en échec pour « ${t.title} » ($rc).');
    }
    return decodeWav(await File(outPath).readAsBytes());
  }

  Future<void> _generate() async {
    final tracks = ref.read(tracksProvider).valueOrNull ?? [];
    final base = tracks.where((t) => t.id == _baseId).firstOrNull;
    final src = tracks
        .where((t) => t.id == _effectiveSrcId(tracks, base))
        .firstOrNull;
    final baseRange = _rangeOf(
      base,
      _baseStartBar.text,
      _baseEndBar.text,
      _baseStartSec.text,
      _baseEndSec.text,
    );
    final srcRange = _rangeOf(
      src,
      _srcStartBar.text,
      _srcEndBar.text,
      _srcStartSec.text,
      _srcEndSec.text,
    );
    if (base == null || src == null || baseRange == null || srcRange == null) {
      setState(
        () => _error = 'Choisis un morceau de base, un enregistrement source et des plages valides.',
      );
      return;
    }
    setState(() {
      _rendering = true;
      _error = null;
      _resultPath = null;
    });
    try {
      final dir = await getTemporaryDirectory();
      final baseWav = await _decode(base, dir);
      final srcWav = await _decode(src, dir);
      final sr = baseWav.sampleRate;
      final fade = double.tryParse(_fade.text) ?? 0;

      final plan = resolveSplice(
        baseWav.frameCount,
        srcWav.frameCount,
        sr,
        SpliceOptions(
          startSec: baseRange.startSec,
          endSec: baseRange.endSec,
          srcStartSec: srcRange.startSec,
          srcEndSec: srcRange.endSec,
          fadeSec: fade,
        ),
      );

      final channels = <Float32List>[];
      for (var c = 0; c < baseWav.numChannels; c++) {
        final baseCh = baseWav.channels[c];
        final srcCh = srcWav
            .channels[c < srcWav.numChannels ? c : srcWav.numChannels - 1];
        final gain = _matchLevel
            ? levelMatchGain(
                srcCh.sublist(plan.a0, plan.a1),
                rmsOf(baseCh, plan.s0, plan.s1),
              )
            : 1.0;
        channels.add(
          spliceChannel(
            baseCh,
            srcCh,
            sr,
            SpliceOptions(
              startSec: baseRange.startSec,
              endSec: baseRange.endSec,
              srcStartSec: srcRange.startSec,
              srcEndSec: srcRange.endSec,
              fadeSec: fade,
              gain: gain,
            ),
          ),
        );
      }

      final wavBytes = encodeWav(channels, sr);
      final outPath =
          '${dir.path}/edit-result-${DateTime.now().millisecondsSinceEpoch}.wav';
      await File(outPath).writeAsBytes(wavBytes);
      await _preview.setFilePath(outPath);
      if (!mounted) return;
      setState(() {
        _resultPath = outPath;
        _resultDuration = plan.outLen / sr;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _rendering = false);
    }
  }

  Future<void> _save() async {
    final tracks = ref.read(tracksProvider).valueOrNull ?? [];
    final base = tracks.where((t) => t.id == _baseId).firstOrNull;
    final src = tracks
        .where((t) => t.id == _effectiveSrcId(tracks, base))
        .firstOrNull;
    if (base == null || src == null || _resultPath == null) {
      setState(() => _error = 'Génère d’abord le montage à enregistrer.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final srcLabel = src.versionLabel ?? frDate(src.recordingDate);
    final zone = _zoneLabel(
      base,
      _baseStartBar.text,
      _baseEndBar.text,
      _baseStartSec.text,
      _baseEndSec.text,
    );
    final err = await uploadTrack(
      TrackUploadMeta(
        file: File(_resultPath!),
        fileName: '${slugify(base.title)}-edit.wav',
        contentType: 'audio/wav',
        title: base.title,
        recordingDate: DateTime.now().toIso8601String().substring(0, 10),
        status: _status,
        versionLabel: 'edit $srcLabel ($zone)',
        duration: _resultDuration,
        tempoBpm: base.tempoBpm,
        offsetSec: base.offsetSec,
        beatsPerBar: base.beatsPerBar,
        structure: base.structure
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
      ),
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _error = err;
        _busy = false;
      });
      return;
    }
    ref.invalidate(tracksProvider);
    if (mounted) context.go('/');
  }

  Widget _rangeInputs(
    Track? track,
    TextEditingController startBar,
    TextEditingController endBar,
    TextEditingController startSec,
    TextEditingController endSec,
    SecRange? range,
    String label,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        if (track != null && track.hasTempo)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: startBar,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Mesure début',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: endBar,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Mesure fin (exclue)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              if (range != null) ...[
                const SizedBox(width: 8),
                Text(
                  '≈ ${fmt(range.startSec)} – ${fmt(range.endSec)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          )
        else
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: startSec,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Début (s)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: endSec,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Fin (s)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
        if (track != null && !track.hasTempo)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Pas de tempo renseigné sur ce morceau : plages en secondes.',
              style: Theme.of(context).textTheme.bodySmall!
                  .copyWith(color: AppColors.primary),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tracks = ref.watch(tracksProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Éditer un morceau')),
      body: tracks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (list) {
          final base = list.where((t) => t.id == _baseId).firstOrNull;
          final effectiveSrcId = _effectiveSrcId(list, base);
          final effectiveSrc = list
              .where((t) => t.id == effectiveSrcId)
              .firstOrNull;

          final baseRange = _rangeOf(
            base,
            _baseStartBar.text,
            _baseEndBar.text,
            _baseStartSec.text,
            _baseEndSec.text,
          );
          final srcRange = _rangeOf(
            effectiveSrc,
            _srcStartBar.text,
            _srcEndBar.text,
            _srcStartSec.text,
            _srcEndSec.text,
          );

          DropdownMenuItem<String> item(Track t) => DropdownMenuItem(
            value: t.id,
            child: Text(
              '${t.title} — ${frDate(t.recordingDate)}'
              '${t.versionLabel != null ? ' · ${t.versionLabel}' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          );

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Remplace une section du morceau de base par un extrait d’un '
                'autre enregistrement, puis enregistre le résultat comme une '
                'nouvelle version (sous-version de la source).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _baseId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Morceau de base',
                  border: OutlineInputBorder(),
                ),
                items: [for (final t in list) item(t)],
                onChanged: (v) => setState(() {
                  _baseId = v;
                  _srcId = null;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: effectiveSrcId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Nouvel enregistrement (source)',
                  border: OutlineInputBorder(),
                ),
                items: [for (final t in list) item(t)],
                onChanged: (v) => setState(() => _srcId = v),
              ),
              const SizedBox(height: 16),
              _rangeInputs(
                base,
                _baseStartBar,
                _baseEndBar,
                _baseStartSec,
                _baseEndSec,
                baseRange,
                'Zone à remplacer dans la base',
              ),
              const SizedBox(height: 12),
              _rangeInputs(
                effectiveSrc,
                _srcStartBar,
                _srcEndBar,
                _srcStartSec,
                _srcEndSec,
                srcRange,
                'Extrait à copier depuis la source',
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _fade,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Crossfade (s) — 0 = coupe sèche',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _status,
                      decoration: const InputDecoration(
                        labelText: 'Statut',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final s in _statuses)
                          DropdownMenuItem(value: s.$1, child: Text(s.$2)),
                      ],
                      onChanged: (v) => setState(() => _status = v ?? 'draft'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _matchLevel,
                onChanged: (v) => setState(() => _matchLevel = v),
                title: const Text(
                  'Égaliser automatiquement les niveaux (RMS) de l’extrait',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton(
                    onPressed:
                        _rendering || _baseId == null || effectiveSrcId == null
                        ? null
                        : _generate,
                    child: Text(_rendering ? 'Montage…' : 'Générer le montage'),
                  ),
                  const SizedBox(width: 8),
                  if (_resultPath != null)
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      child: Text(
                        _busy ? 'Envoi…' : 'Enregistrer comme version',
                      ),
                    ),
                ],
              ),
              if (base != null &&
                  effectiveSrc != null &&
                  baseRange != null &&
                  srcRange != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Remplacement de ${_zoneLabel(base, _baseStartBar.text, _baseEndBar.text, _baseStartSec.text, _baseEndSec.text)} dans « ${base.title} » '
                    'par ${_zoneLabel(effectiveSrc, _srcStartBar.text, _srcEndBar.text, _srcStartSec.text, _srcEndSec.text)} de « ${effectiveSrc.title} »'
                    '${(srcRange.endSec - srcRange.startSec - (baseRange.endSec - baseRange.startSec)).abs() > 0.01 ? ' — durées différentes : les sections après la zone seront décalées.' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (_resultPath != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Résultat'
                  '${_resultDuration != null ? ' · ${fmtDuration(_resultDuration!)}' : ''}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                StreamBuilder<PlayerState>(
                  stream: _preview.playerStateStream,
                  builder: (context, snap) {
                    final playing = snap.data?.playing ?? false;
                    return Row(
                      children: [
                        IconButton.filled(
                          onPressed: () async {
                            if (playing) {
                              await _preview.pause();
                            } else {
                              await _preview.play();
                            }
                          },
                          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('Écouter le montage')),
                      ],
                    );
                  },
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                ErrorBox(message: _error!),
              ],
            ],
          );
        },
      ),
    );
  }
}
