// Écran /settings : préférences utilisateur (téléchargement local des morceaux,
// taille et vidage du cache audio).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/local_cache.dart';
import '../../core/settings.dart';
import '../../l10n/app_localizations.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int? _cacheSize;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    audioCacheSize().then((s) {
      if (mounted) setState(() => _cacheSize = s);
    });
  }

  Future<void> _clearCache() async {
    setState(() => _busy = true);
    final freed = await clearAudioCache();
    if (mounted) {
      setState(() {
        _busy = false;
        _cacheSize = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cache vidé (${fmtBytes(freed)} libérés)')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l.settingsPlayback,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ValueListenableBuilder<bool>(
              valueListenable: localDownloadsEnabled,
              builder: (context, local, _) => SwitchListTile(
                title: const Text('Télécharger les morceaux en local'),
                subtitle: const Text(
                  'Chaque morceau est téléchargé une fois puis lu depuis le '
                  'téléphone. Évite de re-télécharger en streaming à chaque écoute.',
                ),
                value: local,
                onChanged: (v) => setLocalDownloadsEnabled(v),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ValueListenableBuilder<Locale?>(
              valueListenable: appLocale,
              builder: (context, loc, _) => ListTile(
                leading: const Icon(Icons.language),
                title: Text(l.settingsLanguage),
                trailing: DropdownButton<Locale?>(
                  value: loc,
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(value: null, child: Text('Auto')),
                    for (final supported in AppLocalizations.supportedLocales)
                      DropdownMenuItem(
                        value: supported,
                        child: Text(supported.languageCode.toUpperCase()),
                      ),
                  ],
                  onChanged: (v) => setAppLocale(v),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: Text(l.settingsCache),
              subtitle: Text(() {
                final size = _cacheSize;
                if (size == null) return '…';
                return l.settingsCacheUsed.replaceAll('{size}', fmtBytes(size));
              }()),
              trailing: _busy
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: _cacheSize == null || _cacheSize == 0
                          ? null
                          : _clearCache,
                      child: Text(l.settingsClear),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
