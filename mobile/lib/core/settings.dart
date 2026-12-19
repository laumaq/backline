// Préférences utilisateur persistées (SharedPreferences).

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Télécharger les morceaux en local avant lecture (évite de re-télécharger
/// en streaming à chaque écoute). Modifiable dans /settings.
final localDownloadsEnabled = ValueNotifier<bool>(false);

/// Langue de l'app (null = langue du système). Modifiable dans /settings.
final appLocale = ValueNotifier<Locale?>(null);

/// Clé SharedPreferences de l'option de téléchargement local.
const kLocalDownloadsKey = 'download_tracks_locally';

/// Clé SharedPreferences de la langue choisie (ex. "en", "de").
const kAppLocaleKey = 'app_locale';

/// Charge les préférences au démarrage de l'app.
Future<void> initSettings() async {
  final prefs = await SharedPreferences.getInstance();
  localDownloadsEnabled.value = prefs.getBool(kLocalDownloadsKey) ?? false;
  final loc = prefs.getString(kAppLocaleKey);
  if (loc != null && loc.isNotEmpty) appLocale.value = Locale(loc);
}

/// Persiste l'option de téléchargement local et met à jour le notifier.
Future<void> setLocalDownloadsEnabled(bool enabled) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(kLocalDownloadsKey, enabled);
  localDownloadsEnabled.value = enabled;
}

/// Persiste la langue de l'app (null = suivre la langue du système).
Future<void> setAppLocale(Locale? locale) async {
  final prefs = await SharedPreferences.getInstance();
  if (locale == null) {
    await prefs.remove(kAppLocaleKey);
  } else {
    await prefs.setString(kAppLocaleKey, locale.languageCode);
  }
  appLocale.value = locale;
}
