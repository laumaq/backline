// ---------------------------------------------------------------------------
// Localisation manuelle (sans codegen) : 7 langues européennes.
// fr = source ; tr() retombe sur fr si une clé manque dans la langue active.
// ---------------------------------------------------------------------------

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

class AppLocalizations {
  final Locale locale;
  const AppLocalizations(this.locale);

  static const supportedLocales = [
    Locale('fr'), Locale('en'), Locale('de'), Locale('es'),
    Locale('nl'), Locale('it'), Locale('pl'),
  ];

  static const delegate = _Delegate();

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations)!;

  static const List<LocalizationsDelegate<dynamic>> delegates = [
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  String tr(String key) {
    final dict = _dicts[locale.languageCode] ?? _fr;
    return dict[key] ?? _fr[key] ?? key;
  }

  // -- navigation
  String get navTracks => tr('nav.tracks');
  String get navSetlists => tr('nav.setlists');
  String get navTasks => tr('nav.tasks');
  String get navPlanning => tr('nav.planning');
  String get navChat => tr('nav.chat');

  // -- drawer
  String get drawerStudio => tr('drawer.studio');
  String get drawerRecord => tr('drawer.record');
  String get drawerUpload => tr('drawer.upload');
  String get drawerEdit => tr('drawer.edit');
  String get drawerAccount => tr('drawer.account');
  String get drawerNotifications => tr('drawer.notifications');
  String get drawerSettings => tr('drawer.settings');
  String get drawerFinances => tr('drawer.finances');
  String get financesTitle => tr('finances.title');
  String get drawerLogout => tr('drawer.logout');
  String get drawerMyGroups => tr('drawer.myGroups');
  String get groupsTitle => tr('groups.title');
  String get groupsMyGroups => tr('groups.myGroups');
  String get groupsNew => tr('groups.new');
  String get groupsCreate => tr('groups.create');
  String get groupsCreateFirst => tr('groups.createFirst');
  String get groupsCreateHint => tr('groups.createHint');
  String get groupsNamePh => tr('groups.namePh');
  String get groupsNotLinked => tr('groups.notLinked');
  String get scoreTitle => tr('score.title');
  String get scoreNewScore => tr('score.newScore');
  String get scoreSection => tr('score.section');
  String get scoreEmpty => tr('score.empty');
  String get scoreSave => tr('score.save');
  String get scorePlay => tr('score.play');
  String get scoreStop => tr('score.stop');
  String get scoreTempo => tr('score.tempo');
  String get scoreTitlePh => tr('score.titlePh');
  String get scoreAddLane => tr('score.addLane');
  String get scoreDeleteLane => tr('score.deleteLane');
  String get scoreBeats => tr('score.beats');
  String get scoreInstrPiano => tr('score.instrPiano');
  String get scoreInstrGuitarClean => tr('score.instrGuitarClean');
  String get scoreInstrGuitarDrive => tr('score.instrGuitarDrive');
  String get scoreInstrGuitarDisto => tr('score.instrGuitarDisto');
  String get scoreInstrBass => tr('score.instrBass');
  String get scoreInstrDrums => tr('score.instrDrums');
  String get scoreAccNone => tr('score.accNone');
  String get scoreClefTreble => tr('score.clefTreble');
  String get scoreClefBass => tr('score.clefBass');
  String get scoreKeyNone => tr('score.keyNone');
  String get scoreDeleteNote => tr('score.deleteNote');
  String get drawerFooter => tr('drawer.footer');

  // -- settings
  String get settingsTitle => tr('settings.title');
  String get settingsPlayback => tr('settings.playback');
  String get settingsLocalDl => tr('settings.localDl');
  String get settingsLocalDlSub => tr('settings.localDlSub');
  String get settingsCache => tr('settings.cache');
  String get settingsCacheUsed => tr('settings.cacheUsed');
  String get settingsClear => tr('settings.clear');
  String get settingsLanguage => tr('settings.language');

  // -- notifications
  String get notifTitle => tr('notif.title');
  String get notifLogin => tr('notif.login');
  String get notifPrefs => tr('notif.prefs');
  String get notifSaving => tr('notif.saving');
  String get notifMode => tr('notif.mode');
  String get notifInbox => tr('notif.inbox');
  String get notifEmpty => tr('notif.empty');
  String get notifMarkAll => tr('notif.markAll');
  String get notifMarkRead => tr('notif.markRead');
  String notifUnread(int count) =>
      tr('notif.unread').replaceAll('{count}', '$count');
  String notifModeLabel(String mode) => tr('notif.modes.$mode');
  String notifTypeLabel(String type) => tr('notif.types.$type');
  String get notifDeletePollTitle => tr('notif.deletePollTitle');
  String get notifDeletePollBody => tr('notif.deletePollBody');
  String get commonCancel => tr('common.cancel');
  String get commonDelete => tr('common.delete');

  // -- planning (extraits)
  String get planningTitle => tr('planning.title');
  String get planningNone => tr('planning.none');
  String get planningAddRehearsal => tr('planning.addRehearsal');
  String get planningAddConcert => tr('planning.addConcert');
  String get planningAddEvent => tr('planning.addEvent');
  String get planningNoDate => tr('planning.noDate');
  String get planningAddPoll => tr('planning.addPoll');
  String get planningPollTitle => tr('planning.pollTitle');
  String get planningPollHint => tr('planning.pollHint');
  String get planningCancel => tr('common.cancel');
  String get planningCreate => tr('common.create');
  String planningKind(String kind) => tr('kinds.$kind');
  String get commonCreate => tr('common.create');
  String get commonAdd => tr('common.add');
  String get drawerPartitions => tr('drawer.partitions');
  String get partitionsTitle => tr('partitions.title');
  String get partitionsFile => tr('partitions.file');
  String get partitionsTitlePh => tr('partitions.titlePh');
  String get partitionsTrack => tr('partitions.track');
  String get partitionsNoTrack => tr('partitions.noTrack');
  String get partitionsTagsPh => tr('partitions.tagsPh');
  String get partitionsAllTracks => tr('partitions.allTracks');
  String get partitionsTrackFilter => tr('partitions.trackFilter');
  String get partitionsEmpty => tr('partitions.empty');
  String get partitionsCreatedOn => tr('partitions.createdOn');
  String get partitionsOpen => tr('partitions.open');
  String get partitionsDeleteConfirm => tr('partitions.deleteConfirm');
  String get drawerMetro => tr('drawer.metro');
  String get drawerTuner => tr('drawer.tuner');
  String get metroTitle => tr('metro.title');
  String get metroBpm => tr('metro.bpm');
  String get metroStart => tr('metro.start');
  String get metroStop => tr('metro.stop');
  String get metroTap => tr('metro.tap');
  String get tunerTitle => tr('tuner.title');
  String get tunerStart => tr('tuner.start');
  String get tunerStop => tr('tuner.stop');
  String get tunerListening => tr('tuner.listening');
  String get tunerWaiting => tr('tuner.waiting');
  String get tunerCents => tr('tuner.cents');

  // -- mix (EQ par piste)
  String get mixEq => tr('mix.eq');
  String get mixLow => tr('mix.low');
  String get mixMid => tr('mix.mid');
  String get mixHigh => tr('mix.high');
  String get mixHighpass => tr('mix.highpass');
}

class _Delegate extends LocalizationsDelegate<AppLocalizations> {
  const _Delegate();
  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.supportedLocales.any((l) => l.languageCode == locale.languageCode);
  @override
  Future<AppLocalizations> load(Locale locale) async => AppLocalizations(locale);
  @override
  bool shouldReload(_Delegate old) => false;
}

// ---------------------------------------------------------------------------

const _fr = {
  'drawer.metro': 'Métronome', 'drawer.tuner': 'Accordeur', 'metro.title': 'Métronome', 'metro.bpm': 'BPM', 'metro.start': 'Démarrer', 'metro.stop': 'Stop', 'metro.tap': 'Tap tempo', 'tuner.title': 'Accordeur', 'tuner.start': 'Écouter le micro', 'tuner.stop': 'Arrêter', 'tuner.listening': 'Écoute…', 'tuner.waiting': 'Jouez une corde', 'tuner.cents': 'cents',
  'common.add': 'Ajouter', 'drawer.partitions': 'Partitions', 'partitions.title': 'Partitions', 'partitions.file': 'Fichier (PDF, image…)', 'partitions.titlePh': 'Titre de la partition', 'partitions.track': 'Morceau (opt.)', 'partitions.noTrack': 'Sans morceau (partition seule)', 'partitions.tagsPh': 'Étiquettes (séparées par des virgules)', 'partitions.allTracks': 'Toutes les partitions', 'partitions.trackFilter': 'Filtrer par morceau', 'partitions.empty': 'Aucune partition pour l’instant.', 'partitions.createdOn': 'Ajoutée le', 'partitions.open': 'Ouvrir', 'partitions.deleteConfirm': 'Supprimer cette partition ?',
  'nav.tracks': 'Morceaux', 'nav.setlists': 'Setlists', 'nav.tasks': 'Tâches',
  'nav.planning': 'Agenda', 'nav.chat': 'Chat',
  'drawer.studio': 'Studio', 'drawer.record': 'Enregistrer un morceau',
  'drawer.upload': 'Ajouter un fichier audio', 'drawer.edit': 'Remplacer une section…',
  'drawer.account': 'Compte', 'drawer.notifications': 'Notifications',
  'drawer.settings': 'Paramètres', 'drawer.finances': 'Finances', 'finances.title': 'Finances du groupe', 'drawer.logout': 'Se déconnecter',
  'drawer.myGroups': 'Mes groupes', 'groups.title': 'Mes groupes', 'groups.myGroups': 'Tes groupes', 'groups.new': 'Nouveau groupe', 'groups.create': 'Créer le groupe', 'groups.createFirst': 'Crée ton premier groupe', 'groups.createHint': 'Donne un nom à ton groupe pour commencer.', 'groups.namePh': 'Nom du groupe', 'groups.notLinked': 'Compte connecté mais aucun membre lié (members.user_id) — la création du groupe créera aussi ton profil membre.',
  'score.title': 'Éditeur de partition', 'score.newScore': '＋ Nouvelle partition', 'score.section': 'Partitions écrites', 'score.empty': 'Aucune partition écrite.', 'score.save': 'Enregistrer', 'score.play': '▶ Lecture', 'score.stop': '■ Stop', 'score.tempo': 'Tempo (BPM)', 'score.titlePh': 'Titre de la partition', 'score.addLane': '＋ Ajouter une piste', 'score.deleteLane': 'Supprimer la piste', 'score.beats': 'temps', 'score.instrPiano': 'Piano', 'score.instrGuitarClean': 'Guitare clean', 'score.instrGuitarDrive': 'Guitare drive', 'score.instrGuitarDisto': 'Guitare disto', 'score.instrBass': 'Basse', 'score.instrDrums': 'Batterie',
  'score.accNone': 'Sans alt.', 'score.clefTreble': 'Clé de sol', 'score.clefBass': 'Clé de fa', 'score.keyNone': 'Do maj / la min',
  'score.deleteNote': 'Supprimer la note',
  'drawer.footer': 'Backline — gestion de groupe',
  'settings.title': 'Paramètres', 'settings.playback': 'LECTURE',
  'settings.localDl': 'Télécharger les morceaux en local',
  'settings.localDlSub': 'Chaque morceau est téléchargé une fois puis lu depuis le téléphone. Évite de re-télécharger en streaming à chaque écoute.',
  'settings.cache': 'Cache audio local', 'settings.cacheUsed': '{size} utilisés',
  'settings.clear': 'Vider', 'settings.language': 'Langue de l’appli',
  'notif.title': 'Notifications', 'notif.login': 'Connectez-vous pour voir vos notifications.',
  'notif.prefs': 'Préférences', 'notif.saving': 'enregistrement…',
  'notif.mode': 'Mode de réception', 'notif.inbox': 'Boîte de réception',
  'notif.unread': '{count} non lue(s)', 'notif.empty': 'Aucune notification.',
  'notif.markAll': 'Tout lire', 'notif.markRead': 'Marquer comme lu',
  'notif.modes.immediate': 'Lourd — immédiat (push/email)',
  'notif.modes.hourly': 'Moyen — récap horaire',
  'notif.modes.daily': 'Léger — récap quotidien',
  'notif.types.comment': 'Commentaires', 'notif.types.task': 'Tâches',
  'notif.types.event': 'Agenda (répètes/concerts)', 'notif.types.poll': 'Sondages de dispo',
  'notif.types.chat': 'Chat',
  'notif.deletePollTitle': 'Supprimer ce sondage ?',
  'notif.deletePollBody': 'Les votes seront perdus.',
  'common.cancel': 'Annuler', 'common.delete': 'Supprimer', 'common.create': 'Créer',
  'planning.title': 'Agenda', 'planning.none': 'Aucune date à venir.',
  'planning.addRehearsal': 'Répétition', 'planning.addConcert': 'Concert',
  'planning.addEvent': 'Événement', 'planning.noDate': 'Aucune date à venir.',
  'planning.addPoll': 'Sondage de dispo', 'planning.pollTitle': '🗳 Nouveau sondage',
  'planning.pollHint': 'ex. Dispo pour le set du 14/03 ?',
  'kinds.rehearsal': 'Répète', 'kinds.concert': 'Concert',
  'kinds.jam': 'Jam', 'kinds.other': 'Autre',
  'mix.eq': 'EQ', 'mix.low': 'Graves', 'mix.mid': 'Médiums', 'mix.high': 'Aigus', 'mix.highpass': 'Passe-haut 200 Hz',
};

const _en = {
  'drawer.metro': 'Metronome', 'drawer.tuner': 'Tuner', 'metro.title': 'Metronome', 'metro.bpm': 'BPM', 'metro.start': 'Start', 'metro.stop': 'Stop', 'metro.tap': 'Tap tempo', 'tuner.title': 'Tuner', 'tuner.start': 'Listen to mic', 'tuner.stop': 'Stop', 'tuner.listening': 'Listening…', 'tuner.waiting': 'Play a string', 'tuner.cents': 'cents',
  'common.add': 'Add', 'drawer.partitions': 'Sheet music', 'partitions.title': 'Sheet music', 'partitions.file': 'File (PDF, image…)', 'partitions.titlePh': 'Score title', 'partitions.track': 'Track (opt.)', 'partitions.noTrack': 'No track (score only)', 'partitions.tagsPh': 'Tags (comma separated)', 'partitions.allTracks': 'All scores', 'partitions.trackFilter': 'Filter by track', 'partitions.empty': 'No sheet music yet.', 'partitions.createdOn': 'Added on', 'partitions.open': 'Open', 'partitions.deleteConfirm': 'Delete this score?',
  'nav.tracks': 'Tracks', 'nav.setlists': 'Setlists', 'nav.tasks': 'Tasks',
  'nav.planning': 'Schedule', 'nav.chat': 'Chat',
  'drawer.studio': 'Studio', 'drawer.record': 'Record a track',
  'drawer.upload': 'Add an audio file', 'drawer.edit': 'Replace a section…',
  'drawer.account': 'Account', 'drawer.notifications': 'Notifications',
  'drawer.settings': 'Settings', 'drawer.logout': 'Log out',
  'drawer.myGroups': 'My groups', 'groups.title': 'My groups', 'groups.myGroups': 'Your groups', 'groups.new': 'New group', 'groups.create': 'Create group', 'groups.createFirst': 'Create your first group', 'groups.createHint': 'Give your group a name to get started.', 'groups.namePh': 'Group name', 'groups.notLinked': 'Account signed in but no member linked (members.user_id) — creating the group will also create your member profile.',
  'score.title': 'Score editor', 'score.newScore': '＋ New score', 'score.section': 'Written scores', 'score.empty': 'No written score yet.', 'score.save': 'Save', 'score.play': '▶ Play', 'score.stop': '■ Stop', 'score.tempo': 'Tempo (BPM)', 'score.titlePh': 'Score title', 'score.addLane': '＋ Add track', 'score.deleteLane': 'Delete track', 'score.beats': 'beats', 'score.instrPiano': 'Piano', 'score.instrGuitarClean': 'Clean guitar', 'score.instrGuitarDrive': 'Drive guitar', 'score.instrGuitarDisto': 'Distortion guitar', 'score.instrBass': 'Bass', 'score.instrDrums': 'Drums',
  'score.accNone': 'No accidental', 'score.clefTreble': 'Treble clef', 'score.clefBass': 'Bass clef', 'score.keyNone': 'C maj / A min',
  'score.deleteNote': 'Delete note',
  'drawer.footer': 'Backline — band management',
  'settings.title': 'Settings', 'settings.playback': 'PLAYBACK',
  'settings.localDl': 'Download tracks locally',
  'settings.localDlSub': 'Each track is downloaded once, then played from the phone. Avoids re-streaming on every listen.',
  'settings.cache': 'Local audio cache', 'settings.cacheUsed': '{size} used',
  'settings.clear': 'Clear', 'settings.language': 'App language',
  'notif.title': 'Notifications', 'notif.login': 'Log in to see your notifications.',
  'notif.prefs': 'Preferences', 'notif.saving': 'saving…',
  'notif.mode': 'Delivery mode', 'notif.inbox': 'Inbox',
  'notif.unread': '{count} unread', 'notif.empty': 'No notifications.',
  'notif.markAll': 'Mark all read', 'notif.markRead': 'Mark as read',
  'notif.modes.immediate': 'Heavy — immediate (push/email)',
  'notif.modes.hourly': 'Medium — hourly digest',
  'notif.modes.daily': 'Light — daily digest',
  'notif.types.comment': 'Comments', 'notif.types.task': 'Tasks',
  'notif.types.event': 'Schedule (rehearsals/gigs)', 'notif.types.poll': 'Availability polls',
  'notif.types.chat': 'Chat',
  'notif.deletePollTitle': 'Delete this poll?',
  'notif.deletePollBody': 'The votes will be lost.',
  'common.cancel': 'Cancel', 'common.delete': 'Delete', 'common.create': 'Create',
  'planning.title': 'Schedule', 'planning.none': 'No upcoming date.',
  'planning.addRehearsal': 'Rehearsal', 'planning.addConcert': 'Gig',
  'planning.addEvent': 'Event', 'planning.noDate': 'No upcoming date.',
  'planning.addPoll': 'Availability poll', 'planning.pollTitle': '🗳 New poll',
  'planning.pollHint': 'e.g. Available for the gig on 14/03?',
  'kinds.rehearsal': 'Rehearsal', 'kinds.concert': 'Gig',
  'kinds.jam': 'Jam', 'kinds.other': 'Other',
  'mix.eq': 'EQ', 'mix.low': 'Low', 'mix.mid': 'Mid', 'mix.high': 'High', 'mix.highpass': 'High-pass 200 Hz',
};

const _de = {
  'drawer.metro': 'Metronom', 'drawer.tuner': 'Stimmgerät', 'metro.title': 'Metronom', 'metro.bpm': 'BPM', 'metro.start': 'Start', 'metro.stop': 'Stopp', 'metro.tap': 'Tap-Tempo', 'tuner.title': 'Stimmgerät', 'tuner.start': 'Mikrofon abhören', 'tuner.stop': 'Stopp', 'tuner.listening': 'Hören…', 'tuner.waiting': 'Saite anschlagen', 'tuner.cents': 'Cent',
  'common.add': 'Hinzufügen', 'drawer.partitions': 'Noten', 'partitions.title': 'Noten', 'partitions.file': 'Datei (PDF, Bild…)', 'partitions.titlePh': 'Notentitel', 'partitions.track': 'Song (opt.)', 'partitions.noTrack': 'Ohne Song (nur Noten)', 'partitions.tagsPh': 'Tags (kommagetrennt)', 'partitions.allTracks': 'Alle Noten', 'partitions.trackFilter': 'Nach Song filtern', 'partitions.empty': 'Noch keine Noten.', 'partitions.createdOn': 'Hinzugefügt am', 'partitions.open': 'Öffnen', 'partitions.deleteConfirm': 'Diese Noten löschen?',
  'nav.tracks': 'Songs', 'nav.setlists': 'Setlists', 'nav.tasks': 'Aufgaben',
  'nav.planning': 'Probenplan', 'nav.chat': 'Chat',
  'drawer.studio': 'Studio', 'drawer.record': 'Song aufnehmen',
  'drawer.upload': 'Audiodatei hinzufügen', 'drawer.edit': 'Abschnitt ersetzen…',
  'drawer.account': 'Konto', 'drawer.notifications': 'Benachrichtigungen',
  'drawer.settings': 'Einstellungen', 'drawer.logout': 'Abmelden',
  'drawer.myGroups': 'Meine Gruppen', 'groups.title': 'Meine Gruppen', 'groups.myGroups': 'Deine Gruppen', 'groups.new': 'Neue Gruppe', 'groups.create': 'Gruppe erstellen', 'groups.createFirst': 'Erstelle deine erste Gruppe', 'groups.createHint': 'Gib deiner Gruppe einen Namen, um zu starten.', 'groups.namePh': 'Gruppenname', 'groups.notLinked': 'Konto angemeldet, aber kein Mitglied verknüpft (members.user_id) — das Erstellen der Gruppe legt auch dein Mitgliederprofil an.',
  'score.title': 'Partitur-Editor', 'score.newScore': '＋ Neues Partitur', 'score.section': 'Geschriebene Partituren', 'score.empty': 'Noch kein geschriebenes Partitur.', 'score.save': 'Speichern', 'score.play': '▶ Abspielen', 'score.stop': '■ Stopp', 'score.tempo': 'Tempo (BPM)', 'score.titlePh': 'Titel des Partiturs', 'score.addLane': '＋ Spur hinzufügen', 'score.deleteLane': 'Spur löschen', 'score.beats': 'Schläge', 'score.instrPiano': 'Klavier', 'score.instrGuitarClean': 'Clean-Gitarre', 'score.instrGuitarDrive': 'Drive-Gitarre', 'score.instrGuitarDisto': 'Distortion-Gitarre', 'score.instrBass': 'Bass', 'score.instrDrums': 'Schlagzeug',
  'score.accNone': 'Ohne Vorzeichen', 'score.clefTreble': 'Violinschlüssel', 'score.clefBass': 'Bassschlüssel', 'score.keyNone': 'C-Dur / a-Moll',
  'score.deleteNote': 'Note löschen',
  'drawer.footer': 'Backline — Band-Management',
  'settings.title': 'Einstellungen', 'settings.playback': 'WIEDERGABE',
  'settings.localDl': 'Songs lokal herunterladen',
  'settings.localDlSub': 'Jeder Song wird einmal heruntergeladen und dann vom Telefon wiedergegeben. Vermeidet erneutes Streaming.',
  'settings.cache': 'Lokaler Audio-Cache', 'settings.cacheUsed': '{size} belegt',
  'settings.clear': 'Leeren', 'settings.language': 'App-Sprache',
  'notif.title': 'Benachrichtigungen', 'notif.login': 'Melde dich an, um deine Benachrichtigungen zu sehen.',
  'notif.prefs': 'Einstellungen', 'notif.saving': 'Speichern…',
  'notif.mode': 'Zustellmodus', 'notif.inbox': 'Posteingang',
  'notif.unread': '{count} ungelesen', 'notif.empty': 'Keine Benachrichtigungen.',
  'notif.markAll': 'Alle gelesen', 'notif.markRead': 'Als gelesen markieren',
  'notif.modes.immediate': 'Stark — sofort (Push/E-Mail)',
  'notif.modes.hourly': 'Mittel — stündliche Zusammenfassung',
  'notif.modes.daily': 'Leicht — tägliche Zusammenfassung',
  'notif.types.comment': 'Kommentare', 'notif.types.task': 'Aufgaben',
  'notif.types.event': 'Plan (Proben/Konzerte)', 'notif.types.poll': 'Verfügbarkeitsumfragen',
  'notif.types.chat': 'Chat',
  'notif.deletePollTitle': 'Diese Umfrage löschen?',
  'notif.deletePollBody': 'Die Stimmen gehen verloren.',
  'common.cancel': 'Abbrechen', 'common.delete': 'Löschen', 'common.create': 'Erstellen',
  'planning.title': 'Probenplan', 'planning.none': 'Kein kommender Termin.',
  'planning.addRehearsal': 'Probe', 'planning.addConcert': 'Konzert',
  'planning.addEvent': 'Termin', 'planning.noDate': 'Kein kommender Termin.',
  'planning.addPoll': 'Verfügbarkeitsumfrage', 'planning.pollTitle': '🗳 Neue Umfrage',
  'planning.pollHint': 'z. B. Verfügbar am 14.03.?',
  'kinds.rehearsal': 'Probe', 'kinds.concert': 'Konzert',
  'kinds.jam': 'Jam', 'kinds.other': 'Sonstiges',
  'mix.eq': 'EQ', 'mix.low': 'Tiefen', 'mix.mid': 'Mitten', 'mix.high': 'Höhen', 'mix.highpass': 'Hochpass 200 Hz',
};

const _es = {
  'drawer.metro': 'Metrónomo', 'drawer.tuner': 'Afinador', 'metro.title': 'Metrónomo', 'metro.bpm': 'BPM', 'metro.start': 'Iniciar', 'metro.stop': 'Parar', 'metro.tap': 'Tap tempo', 'tuner.title': 'Afinador', 'tuner.start': 'Escuchar micro', 'tuner.stop': 'Parar', 'tuner.listening': 'Escuchando…', 'tuner.waiting': 'Toca una cuerda', 'tuner.cents': 'centésimas',
  'common.add': 'Añadir', 'drawer.partitions': 'Partituras', 'partitions.title': 'Partituras', 'partitions.file': 'Archivo (PDF, imagen…)', 'partitions.titlePh': 'Título de la partitura', 'partitions.track': 'Tema (opc.)', 'partitions.noTrack': 'Sin tema (solo partitura)', 'partitions.tagsPh': 'Etiquetas (por comas)', 'partitions.allTracks': 'Todas las partituras', 'partitions.trackFilter': 'Filtrar por tema', 'partitions.empty': 'Aún no hay partituras.', 'partitions.createdOn': 'Añadida el', 'partitions.open': 'Abrir', 'partitions.deleteConfirm': '¿Eliminar esta partitura?',
  'nav.tracks': 'Temas', 'nav.setlists': 'Setlists', 'nav.tasks': 'Tareas',
  'nav.planning': 'Agenda', 'nav.chat': 'Chat',
  'drawer.studio': 'Estudio', 'drawer.record': 'Grabar un tema',
  'drawer.upload': 'Añadir un archivo de audio', 'drawer.edit': 'Reemplazar una sección…',
  'drawer.account': 'Cuenta', 'drawer.notifications': 'Notificaciones',
  'drawer.settings': 'Ajustes', 'drawer.logout': 'Cerrar sesión',
  'drawer.myGroups': 'Mis grupos', 'groups.title': 'Mis grupos', 'groups.myGroups': 'Tus grupos', 'groups.new': 'Nuevo grupo', 'groups.create': 'Crear grupo', 'groups.createFirst': 'Crea tu primer grupo', 'groups.createHint': 'Dale un nombre a tu grupo para empezar.', 'groups.namePh': 'Nombre del grupo', 'groups.notLinked': 'Cuenta conectada pero sin miembro vinculado (members.user_id) — crear el grupo también creará tu perfil de miembro.',
  'score.title': 'Editor de partituras', 'score.newScore': '＋ Nueva partitura', 'score.section': 'Partituras escritas', 'score.empty': 'Aún no hay partituras escritas.', 'score.save': 'Guardar', 'score.play': '▶ Reproducir', 'score.stop': '■ Parar', 'score.tempo': 'Tempo (BPM)', 'score.titlePh': 'Título de la partitura', 'score.addLane': '＋ Añadir pista', 'score.deleteLane': 'Eliminar pista', 'score.beats': 'tiempos', 'score.instrPiano': 'Piano', 'score.instrGuitarClean': 'Guitarra clean', 'score.instrGuitarDrive': 'Guitarra drive', 'score.instrGuitarDisto': 'Guitarra distorsión', 'score.instrBass': 'Bajo', 'score.instrDrums': 'Batería',
  'score.accNone': 'Sin alteración', 'score.clefTreble': 'Clave de sol', 'score.clefBass': 'Clave de fa', 'score.keyNone': 'Do may / la men',
  'score.deleteNote': 'Eliminar nota',
  'drawer.footer': 'Backline — gestión de banda',
  'settings.title': 'Ajustes', 'settings.playback': 'REPRODUCCIÓN',
  'settings.localDl': 'Descargar los temas en local',
  'settings.localDlSub': 'Cada tema se descarga una vez y luego se reproduce desde el teléfono. Evita redescargar en streaming.',
  'settings.cache': 'Caché de audio local', 'settings.cacheUsed': '{size} usados',
  'settings.clear': 'Vaciar', 'settings.language': 'Idioma de la app',
  'notif.title': 'Notificaciones', 'notif.login': 'Inicia sesión para ver tus notificaciones.',
  'notif.prefs': 'Preferencias', 'notif.saving': 'guardando…',
  'notif.mode': 'Modo de entrega', 'notif.inbox': 'Bandeja de entrada',
  'notif.unread': '{count} sin leer', 'notif.empty': 'Sin notificaciones.',
  'notif.markAll': 'Marcar todo leído', 'notif.markRead': 'Marcar como leído',
  'notif.modes.immediate': 'Intenso — inmediato (push/correo)',
  'notif.modes.hourly': 'Medio — resumen horario',
  'notif.modes.daily': 'Ligero — resumen diario',
  'notif.types.comment': 'Comentarios', 'notif.types.task': 'Tareas',
  'notif.types.event': 'Agenda (ensayos/conciertos)', 'notif.types.poll': 'Encuestas de disponibilidad',
  'notif.types.chat': 'Chat',
  'notif.deletePollTitle': '¿Eliminar esta encuesta?',
  'notif.deletePollBody': 'Los votos se perderán.',
  'common.cancel': 'Cancelar', 'common.delete': 'Eliminar', 'common.create': 'Crear',
  'planning.title': 'Agenda', 'planning.none': 'Sin próxima fecha.',
  'planning.addRehearsal': 'Ensayo', 'planning.addConcert': 'Concierto',
  'planning.addEvent': 'Evento', 'planning.noDate': 'Sin próxima fecha.',
  'planning.addPoll': 'Encuesta de disponibilidad', 'planning.pollTitle': '🗳 Nueva encuesta',
  'planning.pollHint': 'p. ej. ¿Disponible el 14/03?',
  'kinds.rehearsal': 'Ensayo', 'kinds.concert': 'Concierto',
  'kinds.jam': 'Jam', 'kinds.other': 'Otro',
  'mix.eq': 'EQ', 'mix.low': 'Graves', 'mix.mid': 'Medios', 'mix.high': 'Agudos', 'mix.highpass': 'Paso alto 200 Hz',
};

const _nl = {
  'drawer.metro': 'Metronoom', 'drawer.tuner': 'Stemmer', 'metro.title': 'Metronoom', 'metro.bpm': 'BPM', 'metro.start': 'Start', 'metro.stop': 'Stop', 'metro.tap': 'Tap tempo', 'tuner.title': 'Stemmer', 'tuner.start': 'Microfoon beluisteren', 'tuner.stop': 'Stop', 'tuner.listening': 'Luisteren…', 'tuner.waiting': 'Speel een snaar', 'tuner.cents': 'cent',
  'common.add': 'Toevoegen', 'drawer.partitions': 'Bladmuziek', 'partitions.title': 'Bladmuziek', 'partitions.file': 'Bestand (PDF, afbeelding…)', 'partitions.titlePh': 'Titel van de bladmuziek', 'partitions.track': 'Nummer (opt.)', 'partitions.noTrack': 'Zonder nummer (alleen bladmuziek)', 'partitions.tagsPh': 'Tags (kommagescheiden)', 'partitions.allTracks': 'Alle bladmuziek', 'partitions.trackFilter': 'Filter op nummer', 'partitions.empty': 'Nog geen bladmuziek.', 'partitions.createdOn': 'Toegevoegd op', 'partitions.open': 'Openen', 'partitions.deleteConfirm': 'Deze bladmuziek verwijderen?',
  'nav.tracks': 'Nummers', 'nav.setlists': 'Setlists', 'nav.tasks': 'Taken',
  'nav.planning': 'Agenda', 'nav.chat': 'Chat',
  'drawer.studio': 'Studio', 'drawer.record': 'Nummer opnemen',
  'drawer.upload': 'Audiobestand toevoegen', 'drawer.edit': 'Sectie vervangen…',
  'drawer.account': 'Account', 'drawer.notifications': 'Meldingen',
  'drawer.settings': 'Instellingen', 'drawer.logout': 'Afmelden',
  'drawer.myGroups': 'Mijn groepen', 'groups.title': 'Mijn groepen', 'groups.myGroups': 'Jouw groepen', 'groups.new': 'Nieuwe groep', 'groups.create': 'Groep aanmaken', 'groups.createFirst': 'Maak je eerste groep aan', 'groups.createHint': 'Geef je groep een naam om te beginnen.', 'groups.namePh': 'Groepsnaam', 'groups.notLinked': 'Account ingelogd maar geen lid gekoppeld (members.user_id) — de groep aanmaken maakt ook je ledenprofiel aan.',
  'score.title': 'Partituur-editor', 'score.newScore': '＋ Nieuw partituur', 'score.section': 'Geschreven partituren', 'score.empty': 'Nog geen geschreven partituur.', 'score.save': 'Opslaan', 'score.play': '▶ Afspelen', 'score.stop': '■ Stop', 'score.tempo': 'Tempo (BPM)', 'score.titlePh': 'Titel van het partituur', 'score.addLane': '＋ Spoor toevoegen', 'score.deleteLane': 'Spoor verwijderen', 'score.beats': 'slagen', 'score.instrPiano': 'Piano', 'score.instrGuitarClean': 'Clean gitaar', 'score.instrGuitarDrive': 'Drive gitaar', 'score.instrGuitarDisto': 'Distortion gitaar', 'score.instrBass': 'Bas', 'score.instrDrums': 'Drums',
  'score.accNone': 'Zonder voorteken', 'score.clefTreble': 'Violsleutel', 'score.clefBass': 'Bassleutel', 'score.keyNone': 'C maj / a min',
  'score.deleteNote': 'Noot verwijderen',
  'drawer.footer': 'Backline — bandbeheer',
  'settings.title': 'Instellingen', 'settings.playback': 'AFSPELEN',
  'settings.localDl': 'Nummers lokaal downloaden',
  'settings.localDlSub': 'Elke nummer wordt één keer gedownload en daarna vanaf de telefoon abgespeeld.',
  'settings.cache': 'Lokale audio-cache', 'settings.cacheUsed': '{size} gebruikt',
  'settings.clear': 'Wissen', 'settings.language': 'App-taal',
  'notif.title': 'Meldingen', 'notif.login': 'Log in om je meldingen te zien.',
  'notif.prefs': 'Voorkeuren', 'notif.saving': 'opslaan…',
  'notif.mode': 'Levermodus', 'notif.inbox': 'Postvak',
  'notif.unread': '{count} ongelezen', 'notif.empty': 'Geen meldingen.',
  'notif.markAll': 'Alles gelezen', 'notif.markRead': 'Als gelezen markeren',
  'notif.modes.immediate': 'Zwaar — direct (push/e-mail)',
  'notif.modes.hourly': 'Middel — uurlijkse samenvatting',
  'notif.modes.daily': 'Licht — dagelijkse samenvatting',
  'notif.types.comment': 'Reacties', 'notif.types.task': 'Taken',
  'notif.types.event': 'Agenda (repetities/concerten)', 'notif.types.poll': 'Beschikbaarheidspeilingen',
  'notif.types.chat': 'Chat',
  'notif.deletePollTitle': 'Deze peiling verwijderen?',
  'notif.deletePollBody': 'De stemmen gaan verloren.',
  'common.cancel': 'Annuleren', 'common.delete': 'Verwijderen', 'common.create': 'Aanmaken',
  'planning.title': 'Agenda', 'planning.none': 'Geen volgende datum.',
  'planning.addRehearsal': 'Repetitie', 'planning.addConcert': 'Concert',
  'planning.addEvent': 'Afspraak', 'planning.noDate': 'Geen volgende datum.',
  'planning.addPoll': 'Beschikbaarheidspeiling', 'planning.pollTitle': '🗳 Nieuwe peiling',
  'planning.pollHint': 'bv. beschikbaar op 14/03?',
  'kinds.rehearsal': 'Repetitie', 'kinds.concert': 'Concert',
  'kinds.jam': 'Jam', 'kinds.other': 'Overig',
  'mix.eq': 'EQ', 'mix.low': 'Laag', 'mix.mid': 'Midden', 'mix.high': 'Hoog', 'mix.highpass': 'Hoogdoorlaat 200 Hz',
};

const _it = {
  'drawer.metro': 'Metronomo', 'drawer.tuner': 'Accordatore', 'metro.title': 'Metronomo', 'metro.bpm': 'BPM', 'metro.start': 'Avvia', 'metro.stop': 'Stop', 'metro.tap': 'Tap tempo', 'tuner.title': 'Accordatore', 'tuner.start': 'Ascolta microfono', 'tuner.stop': 'Stop', 'tuner.listening': 'In ascolto…', 'tuner.waiting': 'Suona una corda', 'tuner.cents': 'centesimi',
  'common.add': 'Aggiungi', 'drawer.partitions': 'Partiture', 'partitions.title': 'Partiture', 'partitions.file': 'File (PDF, immagine…)', 'partitions.titlePh': 'Titolo della partitura', 'partitions.track': 'Brano (opz.)', 'partitions.noTrack': 'Senza brano (solo partitura)', 'partitions.tagsPh': 'Tag (separati da virgola)', 'partitions.allTracks': 'Tutte le partiture', 'partitions.trackFilter': 'Filtra per brano', 'partitions.empty': 'Nessuna partitura per ora.', 'partitions.createdOn': 'Aggiunta il', 'partitions.open': 'Apri', 'partitions.deleteConfirm': 'Eliminare questa partitura?',
  'nav.tracks': 'Brani', 'nav.setlists': 'Scalette', 'nav.tasks': 'Attività',
  'nav.planning': 'Calendario', 'nav.chat': 'Chat',
  'drawer.studio': 'Studio', 'drawer.record': 'Registra un brano',
  'drawer.upload': 'Aggiungi un file audio', 'drawer.edit': 'Sostituisci una sezione…',
  'drawer.account': 'Account', 'drawer.notifications': 'Notifiche',
  'drawer.settings': 'Impostazioni', 'drawer.logout': 'Disconnetti',
  'drawer.myGroups': 'I miei gruppi', 'groups.title': 'I miei gruppi', 'groups.myGroups': 'I tuoi gruppi', 'groups.new': 'Nuovo gruppo', 'groups.create': 'Crea gruppo', 'groups.createFirst': 'Crea il tuo primo gruppo', 'groups.createHint': 'Dai un nome al tuo gruppo per iniziare.', 'groups.namePh': 'Nome del gruppo', 'groups.notLinked': 'Account connesso ma nessun membro collegato (members.user_id) — la creazione del gruppo creerà anche il tuo profilo membro.',
  'score.title': 'Editor di spartiti', 'score.newScore': '＋ Nuovo spartito', 'score.section': 'Spartiti scritti', 'score.empty': 'Nessuno spartito scritto.', 'score.save': 'Salva', 'score.play': '▶ Riproduci', 'score.stop': '■ Stop', 'score.tempo': 'Tempo (BPM)', 'score.titlePh': 'Titolo dello spartito', 'score.addLane': '＋ Aggiungi traccia', 'score.deleteLane': 'Elimina traccia', 'score.beats': 'battiti', 'score.instrPiano': 'Pianoforte', 'score.instrGuitarClean': 'Chitarra clean', 'score.instrGuitarDrive': 'Chitarra drive', 'score.instrGuitarDisto': 'Chitarra distorsione', 'score.instrBass': 'Basso', 'score.instrDrums': 'Batteria',
  'score.accNone': 'Senza alterazione', 'score.clefTreble': 'Chiave di violino', 'score.clefBass': 'Chiave di basso', 'score.keyNone': 'Do mag / la min',
  'score.deleteNote': 'Elimina nota',
  'drawer.footer': 'Backline — gestione della band',
  'settings.title': 'Impostazioni', 'settings.playback': 'RIPRODUZIONE',
  'settings.localDl': 'Scarica i brani in locale',
  'settings.localDlSub': 'Ogni brano viene scaricato una volta e poi riprodotto dal telefono.',
  'settings.cache': 'Cache audio locale', 'settings.cacheUsed': '{size} usati',
  'settings.clear': 'Svuota', 'settings.language': 'Lingua dell’app',
  'notif.title': 'Notifiche', 'notif.login': 'Accedi per vedere le tue notifiche.',
  'notif.prefs': 'Preferenze', 'notif.saving': 'salvataggio…',
  'notif.mode': 'Modalità di consegna', 'notif.inbox': 'Posta in arrivo',
  'notif.unread': '{count} non lette', 'notif.empty': 'Nessuna notifica.',
  'notif.markAll': 'Segna tutto letto', 'notif.markRead': 'Segna come letto',
  'notif.modes.immediate': 'Intenso — immediato (push/email)',
  'notif.modes.hourly': 'Medio — riepilogo orario',
  'notif.modes.daily': 'Leggero — riepilogo giornaliero',
  'notif.types.comment': 'Commenti', 'notif.types.task': 'Attività',
  'notif.types.event': 'Calendario (prove/concerti)', 'notif.types.poll': 'Sondaggi di disponibilità',
  'notif.types.chat': 'Chat',
  'notif.deletePollTitle': 'Eliminare questo sondaggio?',
  'notif.deletePollBody': 'I voti andranno persi.',
  'common.cancel': 'Annulla', 'common.delete': 'Elimina', 'common.create': 'Crea',
  'planning.title': 'Calendario', 'planning.none': 'Nessuna data in programma.',
  'planning.addRehearsal': 'Prova', 'planning.addConcert': 'Concerto',
  'planning.addEvent': 'Evento', 'planning.noDate': 'Nessuna data in programma.',
  'planning.addPoll': 'Sondaggio di disponibilità', 'planning.pollTitle': '🗳 Nuovo sondaggio',
  'planning.pollHint': 'es. disponibile il 14/03?',
  'kinds.rehearsal': 'Prova', 'kinds.concert': 'Concerto',
  'kinds.jam': 'Jam', 'kinds.other': 'Altro',
  'mix.eq': 'EQ', 'mix.low': 'Bassi', 'mix.mid': 'Medi', 'mix.high': 'Alti', 'mix.highpass': 'Passa-alto 200 Hz',
};

const _pl = {
  'drawer.metro': 'Metronom', 'drawer.tuner': 'Stroik', 'metro.title': 'Metronom', 'metro.bpm': 'BPM', 'metro.start': 'Start', 'metro.stop': 'Stop', 'metro.tap': 'Stuknij tempo', 'tuner.title': 'Stroik', 'tuner.start': 'Słuchaj mikrofonu', 'tuner.stop': 'Stop', 'tuner.listening': 'Słucham…', 'tuner.waiting': 'Zagraj strunę', 'tuner.cents': 'centy',
  'common.add': 'Dodaj', 'drawer.partitions': 'Nuty', 'partitions.title': 'Nuty', 'partitions.file': 'Plik (PDF, obraz…)', 'partitions.titlePh': 'Tytuł nut', 'partitions.track': 'Utwór (opc.)', 'partitions.noTrack': 'Bez utworu (same nuty)', 'partitions.tagsPh': 'Tagi (oddzielone przecinkami)', 'partitions.allTracks': 'Wszystkie nuty', 'partitions.trackFilter': 'Filtruj po utworze', 'partitions.empty': 'Na razie brak nut.', 'partitions.createdOn': 'Dodano', 'partitions.open': 'Otwórz', 'partitions.deleteConfirm': 'Usunąć te nuty?',
  'nav.tracks': 'Utwory', 'nav.setlists': 'Setlisty', 'nav.tasks': 'Zadania',
  'nav.planning': 'Plan', 'nav.chat': 'Czat',
  'drawer.studio': 'Studio', 'drawer.record': 'Nagraj utwór',
  'drawer.upload': 'Dodaj plik audio', 'drawer.edit': 'Zastąp sekcję…',
  'drawer.account': 'Konto', 'drawer.notifications': 'Powiadomienia',
  'drawer.settings': 'Ustawienia', 'drawer.logout': 'Wyloguj się',
  'drawer.myGroups': 'Moje grupy', 'groups.title': 'Moje grupy', 'groups.myGroups': 'Twoje grupy', 'groups.new': 'Nowa grupa', 'groups.create': 'Utwórz grupę', 'groups.createFirst': 'Utwórz swoją pierwszą grupę', 'groups.createHint': 'Nadaj nazwę swojej grupie, aby zacząć.', 'groups.namePh': 'Nazwa grupy', 'groups.notLinked': 'Konto zalogowane, ale żaden członek niepowiązany (members.user_id) — utworzenie grupy utworzy też twój profil członka.',
  'score.title': 'Edytor nut', 'score.newScore': '＋ Nowe nuty', 'score.section': 'Zapisane nuty', 'score.empty': 'Brak zapisanych nut.', 'score.save': 'Zapisz', 'score.play': '▶ Odtwórz', 'score.stop': '■ Stop', 'score.tempo': 'Tempo (BPM)', 'score.titlePh': 'Tytuł nut', 'score.addLane': '＋ Dodaj ścieżkę', 'score.deleteLane': 'Usuń ścieżkę', 'score.beats': 'takty', 'score.instrPiano': 'Pianino', 'score.instrGuitarClean': 'Gitara clean', 'score.instrGuitarDrive': 'Gitara drive', 'score.instrGuitarDisto': 'Gitara przester', 'score.instrBass': 'Bas', 'score.instrDrums': 'Perkusja',
  'score.accNone': 'Bez alteracji', 'score.clefTreble': 'Klucz wiolinowy', 'score.clefBass': 'Klucz basowy', 'score.keyNone': 'C-dur / a-moll',
  'score.deleteNote': 'Usuń nutę',
  'drawer.footer': 'Backline — zarządzanie zespołem',
  'settings.title': 'Ustawienia', 'settings.playback': 'ODTWARZANIE',
  'settings.localDl': 'Pobieraj utwory lokalnie',
  'settings.localDlSub': 'Każdy utwór jest pobierany raz, a potem odtwarzany z telefonu.',
  'settings.cache': 'Lokalna pamięć audio', 'settings.cacheUsed': '{size} użyte',
  'settings.clear': 'Wyczyść', 'settings.language': 'Język aplikacji',
  'notif.title': 'Powiadomienia', 'notif.login': 'Zaloguj się, aby zobaczyć powiadomienia.',
  'notif.prefs': 'Preferencje', 'notif.saving': 'zapisywanie…',
  'notif.mode': 'Tryb dostarczania', 'notif.inbox': 'Skrzynka odbiorcza',
  'notif.unread': '{count} nieprzeczytanych', 'notif.empty': 'Brak powiadomień.',
  'notif.markAll': 'Oznacz wszystkie', 'notif.markRead': 'Oznacz jako przeczytane',
  'notif.modes.immediate': 'Pełny — natychmiast (push/e-mail)',
  'notif.modes.hourly': 'Średni — podsumowanie godzinne',
  'notif.modes.daily': 'Lekki — podsumowanie dzienne',
  'notif.types.comment': 'Komentarze', 'notif.types.task': 'Zadania',
  'notif.types.event': 'Plan (próby/koncerty)', 'notif.types.poll': 'Ankiety dostępności',
  'notif.types.chat': 'Czat',
  'notif.deletePollTitle': 'Usunąć tę ankietę?',
  'notif.deletePollBody': 'Głosy zostaną utracone.',
  'common.cancel': 'Anuluj', 'common.delete': 'Usuń', 'common.create': 'Utwórz',
  'planning.title': 'Plan', 'planning.none': 'Brak nadchodzących terminów.',
  'planning.addRehearsal': 'Próba', 'planning.addConcert': 'Koncert',
  'planning.addEvent': 'Wydarzenie', 'planning.noDate': 'Brak nadchodzących terminów.',
  'planning.addPoll': 'Ankieta dostępności', 'planning.pollTitle': '🗳 Nowa ankieta',
  'planning.pollHint': 'np. dostępny 14.03?',
  'kinds.rehearsal': 'Próba', 'kinds.concert': 'Koncert',
  'kinds.jam': 'Jam', 'kinds.other': 'Inne',
  'mix.eq': 'EQ', 'mix.low': 'Niskie', 'mix.mid': 'Średnie', 'mix.high': 'Wysokie', 'mix.highpass': 'Górnoprzepustowy 200 Hz',
};

const _dicts = {
  'fr': _fr, 'en': _en, 'de': _de, 'es': _es,
  'nl': _nl, 'it': _it, 'pl': _pl,
};
