import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/auth_gate.dart';
import 'features/chat/chat_screen.dart';
import 'features/edit/edit_screen.dart';
import 'features/mix/mix_screen.dart';
import 'features/planning/planning_screen.dart';
import 'features/record/record_screen.dart';
import 'features/tasks/tasks_screen.dart';
import 'features/setlists/setlist_detail_screen.dart';
import 'features/setlists/setlists_screen.dart';
import 'features/tracks/track_detail_screen.dart';
import 'features/upload/upload_screen.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (context, state) => const AuthGate()),
        GoRoute(
          path: '/record',
          builder: (context, state) => const RecordScreen(),
        ),
        GoRoute(
          path: '/upload',
          builder: (context, state) => const UploadScreen(),
        ),
        GoRoute(
          path: '/tracks/:id',
          builder: (context, state) =>
              TrackDetailScreen(trackId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/setlists',
          builder: (context, state) => const SetlistsScreen(),
        ),
        GoRoute(
          path: '/setlists/:id',
          builder: (context, state) =>
              SetlistDetailScreen(setlistId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/tasks',
          builder: (context, state) => const TasksScreen(),
        ),
        GoRoute(
          path: '/planning',
          builder: (context, state) => const PlanningScreen(),
        ),
        GoRoute(
          path: '/edit',
          builder: (context, state) =>
              EditScreen(baseId: state.uri.queryParameters['base']),
        ),
        GoRoute(
          path: '/chat',
          builder: (context, state) => const ChatScreen(channel: 'general'),
        ),
        GoRoute(
          path: '/chat/track/:id',
          builder: (context, state) => ChatScreen(
            channel: 'track:${state.pathParameters['id']}',
            title: 'Chat · morceau',
          ),
        ),
        GoRoute(
          path: '/mix/:projectId',
          builder: (context, state) =>
              MixScreen(projectId: state.pathParameters['projectId']!),
        ),
      ],
    );
    return MaterialApp.router(
      title: 'Black Sun Act',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      routerConfig: router,
    );
  }
}
