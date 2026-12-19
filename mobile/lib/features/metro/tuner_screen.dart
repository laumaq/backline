// Écran /tuner — accordeur : flux micro PCM16 (record) -> tampon 2048 éch.
// -> autocorrélation (core/tuner.dart) -> note + cents en continu.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../../core/tuner.dart';
import '../../core/widgets/app_drawer.dart';
import '../../l10n/app_localizations.dart';

class TunerScreen extends StatefulWidget {
  const TunerScreen({super.key});

  @override
  State<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends State<TunerScreen> {
  static const _sampleRate = 22050;
  static const _window = 2048;

  final _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  Timer? _analyze;
  bool _listening = false;
  NoteInfo? _note;
  final List<double> _buffer = [];

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permission micro refusée')),
        );
      }
      return;
    }
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
      ),
    );
    setState(() => _listening = true);
    _sub = stream.listen((bytes) {
      // PCM16 LE -> doubles, on garde les derniers _window échantillons.
      for (var i = 0; i + 1 < bytes.length; i += 2) {
        _buffer.add((bytes[i] | (bytes[i + 1] << 8)) / 32768.0);
      }
      if (_buffer.length > _window * 4) {
        _buffer.removeRange(0, _buffer.length - _window * 4);
      }
    });
    _analyze = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (_buffer.length < _window) return;
      final window = _buffer.sublist(_buffer.length - _window);
      final f = detectPitch(window, _sampleRate);
      final n = f != null ? freqToNote(f) : null;
      if (mounted) setState(() => _note = n);
    });
  }

  Future<void> _stop() async {
    _analyze?.cancel();
    _analyze = null;
    await _sub?.cancel();
    _sub = null;
    await _recorder.stop();
    _buffer.clear();
    if (mounted) {
      setState(() {
        _listening = false;
        _note = null;
      });
    }
  }

  @override
  void dispose() {
    _analyze?.cancel();
    _sub?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cents = _note?.cents ?? 0;
    final inTune = _note != null && cents.abs() <= 5;
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(leading: const MenuButton(), title: Text('🎸 ${l.tunerTitle}')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Spacer(),
            Text(
              _note != null ? '${_note!.name}${_note!.octave}' : '—',
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    color: inTune ? Colors.green : null,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              _note != null
                  ? '${(_note!.freq * 10).round() / 10} Hz · ${cents >= 0 ? '+' : ''}$cents ${l.tunerCents}'
                  : _listening
                      ? l.tunerListening
                      : l.tunerWaiting,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            // Jauge de cents
            SizedBox(
              height: 12,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: Container(width: 2, color: Theme.of(context).colorScheme.outline),
                  ),
                  if (_note != null)
                    Align(
                      alignment: Alignment(
                        (cents.clamp(-50, 50)) / 50,
                        0,
                      ),
                      child: Container(
                        width: 6,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: inTune ? Colors.green : Colors.amber,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _listening ? _stop : _start,
                style: FilledButton.styleFrom(
                  backgroundColor: _listening ? Colors.red : null,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(_listening ? l.tunerStop : l.tunerStart),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
