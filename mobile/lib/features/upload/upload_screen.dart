// Écran /upload : ajouter un morceau en uploadant un fichier audio existant
// (miroir de la page web /upload). Upload signé vers le bucket "tracks".

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/states.dart';
import '../../core/track_upload.dart';
import '../tracks/tracks_list_screen.dart';

const _statuses = [
  ('draft', 'Brouillon'),
  ('in_progress', 'En travail'),
  ('validated', 'Validé'),
  ('set_ready', 'Prêt pour le set'),
];

class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  File? _file;
  String _fileName = '';
  int _fileSize = 0;
  double? _duration;
  bool _busy = false;
  String? _error;

  final _title = TextEditingController();
  final _version = TextEditingController();
  String _status = 'draft';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _title.dispose();
    _version.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      _error = null;
      _file = null;
      _duration = null;
    });
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
    );
    final f = result?.files.single;
    if (f == null || f.path == null) return;
    final file = File(f.path!);
    setState(() {
      _file = file;
      _fileName = f.name;
      _fileSize = f.size;
    });
    // Durée via les métadonnées du fichier
    try {
      final player = AudioPlayer();
      await player.setFilePath(file.path);
      final d = player.duration;
      await player.dispose();
      if (mounted) {
        setState(() => _duration = d?.inMilliseconds.toDouble());
      }
    } catch (_) {
      // durée inconnue : laissée vide
    }
  }

  String get _mime {
    switch (p.extension(_fileName).toLowerCase()) {
      case '.wav':
        return 'audio/wav';
      case '.mp3':
        return 'audio/mpeg';
      case '.m4a':
      case '.mp4':
        return 'audio/mp4';
      case '.ogg':
        return 'audio/ogg';
      case '.flac':
        return 'audio/flac';
      case '.webm':
        return 'audio/webm';
      default:
        return 'application/octet-stream';
    }
  }

  Future<void> _save() async {
    if (_file == null || _title.text.trim().isEmpty) {
      setState(() => _error = 'Choisis un fichier et un titre.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await uploadTrack(
      TrackUploadMeta(
        file: _file!,
        fileName: _fileName,
        contentType: _mime,
        title: _title.text.trim(),
        recordingDate: _date.toIso8601String().substring(0, 10),
        status: _status,
        versionLabel: _version.text.trim().isEmpty
            ? null
            : _version.text.trim(),
        duration: _duration != null ? _duration! / 1000 : null,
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

  @override
  Widget build(BuildContext context) {
    final tracks = ref.watch(tracksProvider);
    final titles = tracks.valueOrNull?.map((t) => t.title).toSet().toList()
      ?..sort();

    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter un fichier audio')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_file == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 48),
                child: Column(
                  children: [
                    const IconBadge(
                      icon: Icons.audio_file,
                      color: AppColors.primary,
                      size: 88,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _busy ? null : _pick,
                      icon: const Icon(Icons.audio_file),
                      label: const Text('Choisir un fichier audio…'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Row(
              children: [
                const IconBadge(
                  icon: Icons.audio_file,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fileName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${(_fileSize / 1024 / 1024).toStringAsFixed(1)} Mo'
                        '${_duration != null ? ' · ${fmtDuration(_duration! / 1000)}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : _pick,
                  child: const Text('Changer'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Autocomplete<String>(
              optionsBuilder: (value) => (titles ?? []).where(
                (t) => t.toLowerCase().contains(value.text.toLowerCase()),
              ),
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
                    label: Text(
                      frDate(_date.toIso8601String().substring(0, 10)),
                    ),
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
              child: Text(_busy ? 'Envoi…' : 'Ajouter le morceau'),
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
