// Écran /partitions : liste realtime des partitions (avec morceau lié ou non),
// upload (file_picker) avec titre + étiquettes, ouverture via URL signée,
// suppression. Filtre par morceau.

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/widgets/app_drawer.dart';
import '../../core/widgets/states.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_providers.dart';
import '../tracks/tracks_list_screen.dart';
import 'partitions_repository.dart';
import 'scores_repository.dart';

class PartitionsScreen extends ConsumerStatefulWidget {
  const PartitionsScreen({super.key});

  @override
  ConsumerState<PartitionsScreen> createState() => _PartitionsScreenState();
}

class _PartitionsScreenState extends ConsumerState<PartitionsScreen> {
  String _trackFilter = 'all'; // 'all' | 'none' | trackId
  bool _busy = false;

  Future<void> _uploadDialog() async {
    final title = TextEditingController();
    final tags = TextEditingController();
    String? trackId;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setD) {
          final l = AppLocalizations.of(context);
          final tracks = ref.watch(tracksProvider).valueOrNull ?? [];
          return AlertDialog(
            title: Text('📄 ${l.partitionsTitle}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final r = await FilePicker.platform.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'gif'],
                      );
                      if (r != null && r.files.single.path != null) {
                        setD(() {
                          title.text = title.text.isEmpty
                              ? r.files.single.name.replaceAll(RegExp(r'\.[^.]+$'), '')
                              : title.text;
                        });
                        _pickedFile = File(r.files.single.path!);
                      }
                    },
                    icon: const Icon(Icons.attach_file),
                    label: Text(_pickedFile == null ? l.partitionsFile : _pickedFile!.path.split('/').last),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: title,
                    decoration: InputDecoration(labelText: l.partitionsTitlePh),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: trackId,
                    decoration: InputDecoration(labelText: l.partitionsTrack),
                    items: [
                      DropdownMenuItem(value: null, child: Text(l.partitionsNoTrack)),
                      for (final t in tracks)
                        DropdownMenuItem(value: t.id, child: Text(t.title)),
                    ],
                    onChanged: (v) => setD(() => trackId = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: tags,
                    decoration: InputDecoration(labelText: l.partitionsTagsPh),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.commonCancel),
              ),
              FilledButton(
                onPressed: () async {
                  if (_pickedFile == null || title.text.trim().isEmpty) return;
                  Navigator.pop(context);
                  setState(() => _busy = true);
                  final me = ref.read(memberProvider).valueOrNull;
                  final repo = PartitionsRepository();
                  final err = await repo.upload(
                    file: _pickedFile!,
                    title: title.text.trim(),
                    trackId: trackId,
                    tags: tags.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                    uploadedBy: me?.id,
                  );
                  _pickedFile = null;
                  if (mounted) {
                    setState(() => _busy = false);
                    if (err != null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(err)),
                      );
                    }
                  }
                },
                child: Text(l.commonCreate),
              ),
            ],
          );
        },
      ),
    );
    _pickedFile = null;
  }

  File? _pickedFile;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = PartitionsRepository();
    final tracks = ref.watch(tracksProvider).valueOrNull ?? [];
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(leading: const MenuButton(), title: Text(l.partitionsTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _uploadDialog,
        icon: const Icon(Icons.upload_file),
        label: Text(l.commonAdd),
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              initialValue: _trackFilter,
              decoration: InputDecoration(labelText: l.partitionsTrackFilter, border: const OutlineInputBorder(), isDense: true),
              items: [
                DropdownMenuItem(value: 'all', child: Text(l.partitionsAllTracks)),
                DropdownMenuItem(value: 'none', child: Text(l.partitionsNoTrack)),
                for (final t in tracks) DropdownMenuItem(value: t.id, child: Text(t.title)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _trackFilter = v);
              },
            ),
          ),
          // Partitions écrites (éditeur piano-roll)
          StreamBuilder<List<Score>>(
            stream: ScoresRepository().watch(),
            builder: (context, snap) {
              final scores = snap.data ?? [];
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(l.scoreSection,
                            style: Theme.of(context).textTheme.titleSmall),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => context.push('/score'
                              '${_trackFilter != 'all' && _trackFilter != 'none' ? '?track=$_trackFilter' : ''}'),
                          icon: const Icon(Icons.add),
                          label: Text(l.scoreNewScore),
                        ),
                      ],
                    ),
                    if (scores.isEmpty)
                      Text(l.scoreEmpty, style: Theme.of(context).textTheme.bodySmall)
                    else
                      SizedBox(
                        height: 44,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: scores.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            final sc = scores[i];
                            return InputChip(
                              label: Text('🎹 ${sc.title}'),
                              onPressed: () => context.push('/score?id=${sc.id}'),
                              onDeleted: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: Text(l.partitionsDeleteConfirm),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.commonCancel)),
                                      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.commonDelete)),
                                    ],
                                  ),
                                );
                                if (ok == true) await ScoresRepository().remove(sc.id);
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: StreamBuilder<List<Partition>>(
              stream: repo.watch(),
              builder: (context, snap) {
                final all = snap.data ?? [];
                final visible = _trackFilter == 'all'
                    ? all
                    : _trackFilter == 'none'
                        ? all.where((p) => p.trackId == null).toList()
                        : all.where((p) => p.trackId == _trackFilter).toList();
                if (visible.isEmpty) {
                  return Center(child: Text(l.partitionsEmpty));
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final p = visible[i];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.picture_as_pdf),
                        title: Text(p.title),
                        subtitle: Text(
                          '${l.partitionsCreatedOn} ${frDate(p.createdAt)}'
                          '${p.trackId != null ? ' · ${p.trackTitle ?? '…'}' : ' · ${l.partitionsNoTrack}'}'
                          '${p.tags.isNotEmpty ? ' · ${p.tags.map((t) => '#$t').join(' ')}' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: l.partitionsOpen,
                              icon: const Icon(Icons.open_in_new),
                              onPressed: () async {
                                final url = await repo.signedUrl(p.fileUrl);
                                await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                              },
                            ),
                            IconButton(
                              tooltip: l.commonDelete,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: Text(l.partitionsDeleteConfirm),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.commonCancel)),
                                      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.commonDelete)),
                                    ],
                                  ),
                                );
                                if (ok == true) await repo.remove(p);
                              },
                            ),
                          ],
                        ),
                        onTap: p.trackId != null
                            ? () => context.push('/tracks/${p.trackId}')
                            : null,
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
