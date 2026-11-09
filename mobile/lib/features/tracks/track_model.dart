class Track {
  final String id;
  final String title;
  final String recordingDate;
  final String fileUrl;
  final String? status;
  final String? versionLabel;
  final double? duration;
  final double? tempoBpm;

  const Track({
    required this.id,
    required this.title,
    required this.recordingDate,
    required this.fileUrl,
    this.status,
    this.versionLabel,
    this.duration,
    this.tempoBpm,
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
      );

  DateTime get date => DateTime.parse(recordingDate);
}

const statusLabels = {
  'draft': 'Brouillon',
  'in_progress': 'En travail',
  'validated': 'Validé',
  'set_ready': 'Prêt pour le set',
};

String statusLabel(String? value) => statusLabels[value] ?? '—';
