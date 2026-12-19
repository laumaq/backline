import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:backline/features/tracks/track_model.dart';
import 'package:backline/features/tracks/tracks_list_screen.dart'
    show renameDialogForTest;

void main() {
  testWidgets('rename dialog: cancel does not throw', (tester) async {
    final track = Track(
      id: 't1',
      title: 'Pils Frahm',
      recordingDate: '2026-12-14',
      fileUrl: 'x/y.wav',
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Consumer(
              builder: (context, ref, _) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => renameDialogForTest(context, ref, track),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Renommer'), findsOneWidget);
    // cancel
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Renommer'), findsNothing);
  });
}
