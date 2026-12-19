// Batterie de tests de la structure (sections) — miroir de tests/structure.test.ts (web).
import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/structure.dart';

void main() {
  test('les sections sans couleur reçoivent une palette cyclique sans doublon adjacent', () {
    final sections = List.generate(
      10,
      (i) => TrackSection(label: 'Section ${i + 1}', startBar: i * 8 + 1, endBar: i * 8 + 8),
    );
    final colored = withSectionColors(sections);
    expect(
      colored.map((s) => s.color).toList(),
      [...sectionColors, sectionColors[0], sectionColors[1]],
    );
    for (var i = 1; i < colored.length; i++) {
      expect(colored[i].color, isNot(colored[i - 1].color));
    }
  });

  test('les couleurs manuelles sont conservées et la suivante diffère', () {
    final sections = [
      TrackSection(label: 'Intro', startBar: 1, endBar: 8, color: '#123456'),
    ];
    expect(withSectionColors(sections)[0].color, '#123456');
    expect(nextSectionColor(sections), isNot('#123456'));
  });

  test('une insertion entre deux sections choisit une couleur distincte des voisines', () {
    final sections = [
      TrackSection(label: 'Intro', startBar: 1, endBar: 8, color: sectionColors[0]),
      TrackSection(label: 'Refrain', startBar: 17, endBar: 24, color: sectionColors[1]),
    ];
    final inserted = sectionColorForRange(sections, 9);
    expect(inserted, isNot(sectionColors[0]));
    expect(inserted, isNot(sectionColors[1]));
  });

  test('TrackSection : JSON aller-retour', () {
    const s = TrackSection(label: 'Pont', startBar: 9, endBar: 12, color: '#22c55e');
    final back = TrackSection.fromJson(s.toJson());
    expect(back.label, 'Pont');
    expect(back.startBar, 9);
    expect(back.endBar, 12);
    expect(back.color, '#22c55e');
  });

  test('sectionColorToRgb convertit une couleur hex', () {
    expect(sectionColorToRgb('#22c55e'), (r: 0x22, g: 0xc5, b: 0x5e));
    // couleur invalide -> première couleur de la palette
    expect(sectionColorToRgb('noir'), (r: 0xef, g: 0x44, b: 0x44));
  });

  test('nextSectionColor sur structure vide = première couleur', () {
    expect(nextSectionColor(const []), sectionColors[0]);
  });
}
