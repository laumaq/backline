class Track {
  final String id;
  final String title;
  final String recordingDate;
  final String fileUrl;
  final String? status;
  final String? versionLabel;
  final double? duration;
  final double? tempoBpm;
  final double offsetSec;
  final int beatsPerBar;
  final List<dynamic> structure;
  final String? keySignature;
  final int? capo;
  final List<String> tags;

  const Track({
    required this.id,
    required this.title,
    required this.recordingDate,
    required this.fileUrl,
    this.status,
    this.versionLabel,
    this.duration,
    this.tempoBpm,
    this.offsetSec = 0,
    this.beatsPerBar = 4,
    this.structure = const [],
    this.keySignature,
    this.capo,
    this.tags = const [],
  });

  factory Track.fromJson(Map<String, dynamic> j) => Track(
    id: j['id'] as String,
    title: j['title'] as String,
    recordingDate: j['recording_date'] as String,
    fileUrl: j['file_url'] as String,
    status: j['status'] as String?,
    versionLabel: j['version_label'] as String?,
    duration: (j['duration'] as num?)?.toDouble(),
    tempoBpm: (j['tempo_bpm'] as num?)?.toDouble(),
    offsetSec: (j['offset_sec'] as num?)?.toDouble() ?? 0,
    beatsPerBar: (j['beats_per_bar'] as num?)?.toInt() ?? 4,
    structure: (j['structure'] as List?) ?? const [],
    keySignature: j['key_signature'] as String?,
    capo: (j['capo'] as num?)?.toInt(),
    tags: ((j['tags'] as List?) ?? const []).map((e) => e.toString()).toList(),
  );

  DateTime get date => DateTime.parse(recordingDate);

  bool get hasTempo => tempoBpm != null && tempoBpm! > 0;
}

const statusLabels = {
  'draft': 'Brouillon',
  'in_progress': 'En travail',
  'validated': 'Validé',
  'set_ready': 'Prêt pour le set',
};

String statusLabel(String? value) => statusLabels[value] ?? '—';
