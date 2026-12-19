// ---------------------------------------------------------------------------
// Structure d'un morceau (sections) : palette de couleurs cyclique sans
// doublon adjacent. Port Dart de src/lib/structure.ts (cohérence web/app).
// ---------------------------------------------------------------------------

class TrackSection {
  final String label;
  final int startBar;
  final int endBar;
  final String? color;
  const TrackSection({
    required this.label,
    required this.startBar,
    required this.endBar,
    this.color,
  });
  TrackSection copyWith({String? color}) => TrackSection(
    label: label,
    startBar: startBar,
    endBar: endBar,
    color: color ?? this.color,
  );
  Map<String, dynamic> toJson() => {
    'label': label,
    'startBar': startBar,
    'endBar': endBar,
    if (color != null) 'color': color,
  };
  factory TrackSection.fromJson(Map<String, dynamic> j) => TrackSection(
    label: j['label'] as String? ?? '',
    startBar: (j['startBar'] as num?)?.toInt() ?? 1,
    endBar: (j['endBar'] as num?)?.toInt() ?? 1,
    color: j['color'] as String?,
  );
}

const List<String> sectionColors = [
  '#ef4444',
  '#f97316',
  '#eab308',
  '#22c55e',
  '#06b6d4',
  '#3b82f6',
  '#8b5cf6',
  '#ec4899',
];

bool _isHexColor(String? color) =>
    color != null && RegExp(r'^#[0-9a-f]{6}$', caseSensitive: false).hasMatch(color);

/// Couleur attribuée à une section commençant à [startBar], en évitant les
/// couleurs des sections précédente et suivante.
String sectionColorForRange(List<TrackSection> sections, int startBar) {
  final sorted = [...sections]..sort((a, b) => a.startBar.compareTo(b.startBar));
  TrackSection? previous;
  for (final s in sorted.reversed) {
    if (s.startBar < startBar) {
      previous = s;
      break;
    }
  }
  TrackSection? next;
  for (final s in sorted) {
    if (s.startBar >= startBar) {
      next = s;
      break;
    }
  }
  final previousColor = previous?.color;
  final nextColor = next?.color;
  final previousIndex = previousColor != null ? sectionColors.indexOf(previousColor) : -1;

  for (var step = 1; step <= sectionColors.length; step++) {
    final color = sectionColors[(previousIndex + step + sectionColors.length) % sectionColors.length];
    if (color.toLowerCase() != previousColor?.toLowerCase() &&
        color.toLowerCase() != nextColor?.toLowerCase()) {
      return color;
    }
  }
  return sectionColors[0];
}

/// Attribue une couleur à chaque section sans couleur (palette cyclique,
/// sans doublon adjacent).
List<TrackSection> withSectionColors(List<TrackSection> sections) {
  final colored = <TrackSection>[];
  for (final section in sections) {
    var color = _isHexColor(section.color)
        ? section.color!
        : sectionColorForRange(colored, section.startBar);

    final lastColor = colored.isNotEmpty ? colored.last.color?.toLowerCase() : null;
    if (lastColor != null && color.toLowerCase() == lastColor) {
      color = sectionColorForRange(colored, section.startBar);
    }

    colored.add(section.copyWith(color: color));
  }
  return colored;
}

/// Couleur suggérée pour une nouvelle section ajoutée à la fin.
String nextSectionColor(List<TrackSection> sections) {
  final colored = withSectionColors(sections);
  return sectionColorForRange(
    colored,
    colored.isEmpty ? 1 : colored.last.startBar + 1,
  );
}

/// Couleur hex -> (r, g, b) ; couleur invalide -> première couleur de palette.
({int r, int g, int b}) sectionColorToRgb(String color) {
  final normalized = _isHexColor(color) ? color : sectionColors[0];
  return (
    r: int.parse(normalized.substring(1, 3), radix: 16),
    g: int.parse(normalized.substring(3, 5), radix: 16),
    b: int.parse(normalized.substring(5, 7), radix: 16),
  );
}
