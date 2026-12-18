// Écran /record : enregistrer directement un morceau au micro (miroir web).
// Wakelock pendant la prise ; l'enregistrement continue écran éteint tant
// que l'app n'est pas tuée (vrai service foreground en phase « polish »).

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/audio_edit.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/track_upload.dart';
import '../../core/widgets/states.dart';
import '../tracks/tracks_list_screen.dart';

const _statuses = [
  ('draft', 'Brouillon'),
  ('in_progress', 'En travail'),
  ('validated', 'Validé'),
  ('set_ready', 'Prêt pour le set'),
];

class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({super.key});

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  final _recorder = AudioRecorder();
  final _previewPlayer = AudioPlayer();
  Timer? _timer;

  bool _recording = false;
  bool _busy = false;
  int _elapsed = 0;
  String? _filePath;
  double? _duration;
  String? _error;

  final _title = TextEditingController();
  final _version = TextEditingController();
  String _status = 'draft';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _previewPlayer.dispose();
    _title.dispose();
    _version.dispose();
    unawaited(FlutterForegroundTask.stopService());
    unawaited(WakelockPlus.disable());
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _filePath = null;
      _duration = null;
      _elapsed = 0;
    });
    if (!await _recorder.hasPermission()) {
      setState(() => _error = 'Permission micro refusée.');
      return;
    }
    // Service foreground Android : l'enregistrement continue 100 % écran
    // éteint (la notification est obligatoire pour un service foreground).
    final notifPerm = await FlutterForegroundTask.checkNotificationPermission();
    if (notifPerm != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    await FlutterForegroundTask.startService(
      notificationTitle: 'Enregistrement en cours',
      notificationText: 'Le micro enregistre, même écran éteint.',
    );
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/enregistrement-${DateTime.now().millisecondsSinceEpoch}.wav';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 44100,
        numChannels: 1,
      ),
      path: path,
    );
    await WakelockPlus.enable();
    setState(() => _recording = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed++);
    });
  }

  Future<void> _stop() async {
    final path = await _recorder.stop();
    _timer?.cancel();
    _timer = null;
    await FlutterForegroundTask.stopService();
    await WakelockPlus.disable();
    if (!mounted) return;
    // Le plugin `record` écrit du PCM 16 bits BRUT (sans en-tête RIFF) :
    // on ré-encapsule en WAV valide avant lecture/upload.
    String? fixedPath;
    if (path != null) {
      final file = File(path);
      final bytes = await file.readAsBytes();
      if (!isWav(bytes)) {
        const sampleRate = 44100, numChannels = 1;
        fixedPath = path;
        await file.writeAsBytes(pcm16ToWav(bytes, sampleRate, numChannels));
      }
    }
    final effectivePath = fixedPath ?? path;
    setState(() {
      _recording = false;
      _filePath = effectivePath;
    });
    if (effectivePath != null) {
      await _previewPlayer.setFilePath(effectivePath);
      final d = _previewPlayer.duration;
      if (mounted) setState(() => _duration = d?.inMilliseconds.toDouble() ?? 0);
    }
  }

  Future<void> _save() async {
    if (_filePath == null || _title.text.trim().isEmpty) {
      setState(() => _error = 'Titre requis.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await uploadTrack(TrackUploadMeta(
      file: File(_filePath!),
      fileName: 'enregistrement-${_date.toIso8601String().substring(0, 10)}.wav',
      contentType: 'audio/wav',
      title: _title.text.trim(),
      recordingDate: _date.toIso8601String().substring(0, 10),
      status: _status,
      versionLabel: _version.text.trim().isEmpty ? null : _version.text.trim(),
      duration: _duration != null ? _duration! / 1000 : null,
    ));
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

  @override
  Widget build(BuildContext context) {
    final tracks = ref.watch(tracksProvider);
    final titles = (tracks.valueOrNull
            ?.map((t) => t.title)
            .toSet()
            .toList()
          ?..sort()) ??
        <String>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Enregistrer un morceau')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Column(
              children: [
                if (!_recording && _filePath == null)
                  GestureDetector(
                    onTap: _busy ? null : _start,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Theme.of(context)
                                .extension<BacklineTheme>()!
                                .recordRed,
                            Theme.of(context)
                                .extension<BacklineTheme>()!
                                .recordRed
                                .withValues(alpha: 0.75),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context)
                                .extension<BacklineTheme>()!
                                .recordRed
                                .withValues(alpha: 0.35),
                            blurRadius: 32,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.fiber_manual_record,
                        size: 52,
                        color: Colors.white,
                      ),
                    ),
                  ),
                if (_recording) ...[
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context)
                            .extension<BacklineTheme>()!
                            .recordRed,
                        width: 3,
                      ),
                    ),
                    child: IconButton(
                      onPressed: _stop,
                      icon: const Icon(Icons.stop, size: 44),
                      color: Theme.of(context).extension<BacklineTheme>()!.recordRed,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        color: Theme.of(context).extension<BacklineTheme>()!.recordRed,
                        size: 12,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        fmtDuration(_elapsed.toDouble()),
                        style: Theme.of(context).textTheme.displayMedium
                            ?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ],
                  ),
                ],
                if (!_recording && _filePath != null) ...[
                  const Icon(Icons.check_circle, color: AppColors.success, size: 40),
                  const SizedBox(height: 8),
                  Text(
                    'Enregistré · ${fmtDuration((_duration ?? 0) / 1000)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _filePath = null;
                        _duration = null;
                        _elapsed = 0;
                      });
                    },
                    child: const Text('Refaire un take'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              _recording
                  ? 'Service foreground actif : l’enregistrement continue même écran éteint.'
                  : 'Le micro enregistre directement un nouveau morceau (ou une nouvelle version).',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
          if (_filePath != null) ...[
            const SizedBox(height: 12),
            _PreviewPlayer(player: _previewPlayer),
            const SizedBox(height: 16),
            Autocomplete<String>(
              optionsBuilder: (value) => titles.where(
                  (t) => t.toLowerCase().contains(value.text.toLowerCase())),
              onSelected: (t) => _title.text = t,
              fieldViewBuilder: (context, controller, focus, onSubmit) {
                return TextField(
                  controller: controller,
                  focusNode: focus,
                  onChanged: (v) => _title.text = v,
                  onSubmitted: (_) => onSubmit(),
                  decoration: const InputDecoration(
                    labelText: 'Titre du morceau',
                    border: OutlineInputBorder(),
                  ),
                );
              },
            ),
            const SizedBox(height: 4),
            Text(
              'Choisis un titre existant pour ajouter une version du même morceau.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (d != null && mounted) setState(() => _date = d);
                    },
                    icon: const Icon(Icons.calendar_today),
                    label: Text(frDate(_date.toIso8601String().substring(0, 10))),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _version,
                    decoration: const InputDecoration(
                      labelText: 'Libellé de version (opt.)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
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
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Envoi…' : 'Enregistrer le morceau'),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorBox(message: _error!),
          ],
        ],
      ),
    );
  }
}

class _PreviewPlayer extends StatefulWidget {
  final AudioPlayer player;
  const _PreviewPlayer({required this.player});

  @override
  State<_PreviewPlayer> createState() => _PreviewPlayerState();
}

class _PreviewPlayerState extends State<_PreviewPlayer> {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlayerState>(
      stream: widget.player.playerStateStream,
      builder: (context, snap) {
        final playing = snap.data?.playing ?? false;
        return Row(
          children: [
            IconButton.filled(
              onPressed: () async {
                if (playing) {
                  await widget.player.pause();
                } else {
                  await widget.player.play();
                }
              },
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            ),
            const SizedBox(width: 8),
            const Expanded(child: Text('Écouter le take')),
          ],
        );
      },
    );
  }
}
