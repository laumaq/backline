import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/player_service.dart';
import 'core/supabase.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initSupabase();
  // Service foreground microphone (déclaré dans AndroidManifest.xml) :
  // requis par FlutterForegroundTask.startService à l'enregistrement.
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'bsa_record',
      channelName: 'Enregistrement',
      channelDescription: 'Enregistrement micro même écran éteint',
    ),
    iosNotificationOptions: const IOSNotificationOptions(),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.nothing(),
    ),
  );
  // Lecteur global avec contrôles média écran verrouillé (service foreground
  // mediaPlayback : la lecture continue écran éteint).
  await AudioService.init(
    builder: () => PlayerService.instance,
    config: const AudioServiceConfig(
      androidNotificationChannelName: 'Lecture BSA',
      androidNotificationChannelDescription: 'Contrôles de lecture du portail',
      androidNotificationIcon: 'mipmap/ic_launcher',
      androidNotificationOngoing: false,
    ),
  );
  runApp(const ProviderScope(child: AudioServiceWidget(child: App())));
}
