import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/settings.dart';
import 'core/supabase.dart';
import 'core/theme/app_theme.dart';
import 'l10n/app_localizations.dart';
import 'core/widgets/mini_player.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/auth_providers.dart';
import 'features/auth/groups_screen.dart';
import 'features/chat/chat_screen.dart';
import 'features/edit/edit_screen.dart';
import 'features/mix/mix_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/partitions/partitions_screen.dart';
import 'features/partitions/score_screen.dart';
import 'features/metro/metro_screen.dart';
import 'features/metro/tuner_screen.dart';
import 'features/planning/planning_screen.dart';
import 'features/player/now_playing_screen.dart';
import 'features/record/record_screen.dart';
import 'features/tasks/tasks_screen.dart';
import 'features/finances/finances_screen.dart';
import 'features/setlists/setlist_detail_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/setlists/setlists_screen.dart';
import 'features/tracks/track_detail_screen.dart';
import 'features/upload/upload_screen.dart';

/// Transition douce (fade + léger slide) pour les pages poussées.
CustomTransitionPage _page(LocalKey key, Widget child) => CustomTransitionPage(
  key: key,
  child: child,
  transitionDuration: const Duration(milliseconds: 220),
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    final slide = Tween(
      begin: const Offset(0.06, 0),
      end: Offset.zero,
    ).chain(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(position: animation.drive(slide), child: child),
    );
  },
);

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => _Shell(shell: shell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (context, state) => const AuthGate(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/setlists',
                  builder: (context, state) => const SetlistsScreen(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/tasks',
                  builder: (context, state) => const TasksScreen(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/planning',
                  builder: (context, state) => const PlanningScreen(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/chat',
                  builder: (context, state) =>
                      const ChatScreen(channel: 'general'),
                ),
              ],
            ),
          ],
        ),
        GoRoute(
          path: '/now-playing',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const NowPlayingScreen()),
        ),
        GoRoute(
          path: '/planning/past',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const PastPlanningScreen()),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const SettingsScreen()),
        ),
        GoRoute(
          path: '/metro',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const MetroScreen()),
        ),
        GoRoute(
          path: '/tuner',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const TunerScreen()),
        ),
        GoRoute(
          path: '/partitions',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const PartitionsScreen()),
        ),
        GoRoute(
          path: '/finances',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const FinancesScreen()),
        ),
        GoRoute(
          path: '/notifications',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const NotificationsScreen()),
        ),
        GoRoute(
          path: '/record',
          pageBuilder: (context, state) => _page(state.pageKey, const RecordScreen()),
        ),
        GoRoute(
          path: '/upload',
          pageBuilder: (context, state) => _page(state.pageKey, const UploadScreen()),
        ),
        GoRoute(
          path: '/tracks/:id',
          pageBuilder: (context, state) => _page(
            state.pageKey,
            TrackDetailScreen(trackId: state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/setlists/:id',
          pageBuilder: (context, state) => _page(
            state.pageKey,
            SetlistDetailScreen(setlistId: state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/edit',
          pageBuilder: (context, state) => _page(
            state.pageKey,
            EditScreen(baseId: state.uri.queryParameters['base']),
          ),
        ),
        GoRoute(
          path: '/chat/track/:id',
          pageBuilder: (context, state) => _page(
            state.pageKey,
            ChatScreen(
              channel: 'track:${state.pathParameters['id']}',
              title: 'Chat · morceau',
            ),
          ),
        ),
        GoRoute(
          path: '/mix/:projectId',
          pageBuilder: (context, state) => _page(
            state.pageKey,
            MixScreen(projectId: state.pathParameters['projectId']!),
          ),
        ),
        GoRoute(
          path: '/score',
          pageBuilder: (context, state) => _page(
            state.pageKey,
            ScoreScreen(
              scoreId: state.uri.queryParameters['id'],
              trackId: state.uri.queryParameters['track'],
            ),
          ),
        ),
        GoRoute(
          path: '/groups',
          pageBuilder: (context, state) =>
              _page(state.pageKey, const GroupsScreen()),
        ),
      ],
    );
    return ValueListenableBuilder<Locale?>(
      valueListenable: appLocale,
      builder: (context, locale, _) => MaterialApp.router(
        title: 'Backline',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.dark,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.delegates,
        routerConfig: router,
      ),
    );
  }
}

/// Shell principal : contenu de l'onglet + mini-lecteur + barre de navigation.
/// Hors connexion (écran de login), le chrome est masqué : plein écran.
class _Shell extends ConsumerWidget {
  final StatefulNavigationShell shell;
  const _Shell({required this.shell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn =
        supabase.auth.currentUser != null ||
        ref.watch(authStateProvider).valueOrNull?.session != null;
    if (!loggedIn) return Scaffold(body: shell);

    return Scaffold(
      body: Column(
        children: [
          Expanded(child: shell),
          const MiniPlayer(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(
          i,
          initialLocation: i == shell.currentIndex,
        ),
        destinations: [
          for (final d in _destinations(context))
            NavigationDestination(icon: Icon(d.$1), label: d.$2),
        ],
      ),
    );
  }

  static List<(IconData, String)> _destinations(BuildContext context) {
    final l = AppLocalizations.of(context);
    return [
      (Icons.music_note, l.navTracks),
      (Icons.playlist_play, l.navSetlists),
      (Icons.task_alt, l.navTasks),
      (Icons.calendar_month, l.navPlanning),
      (Icons.forum, l.navChat),
    ];
  }
}
