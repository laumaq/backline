import { test } from "node:test";
import assert from "node:assert/strict";
import {
  nextSectionColor,
  SECTION_COLORS,
  sectionColorForRange,
  withSectionColors,
} from "../src/lib/structure.ts";
import type { TrackSection } from "../src/lib/types.ts";

test("les sections sans couleur reçoivent une palette cyclique sans doublon adjacent", () => {
  const sections: TrackSection[] = Array.from({ length: 10 }, (_, index) => ({
    label: `Section ${index + 1}`,
    startBar: index * 8 + 1,
    endBar: index * 8 + 8,
  }));
  const colored = withSectionColors(sections);

  assert.deepEqual(
    colored.map((section) => section.color),
    [...SECTION_COLORS, SECTION_COLORS[0], SECTION_COLORS[1]]
  );
  assert.ok(colored.every((section, index) => index === 0 || section.color !== colored[index - 1].color));
});

test("les couleurs manuelles sont conservées et la suivante diffère", () => {
  const sections: TrackSection[] = [
    { label: "Intro", startBar: 1, endBar: 8, color: "#123456" },
  ];
  assert.equal(withSectionColors(sections)[0].color, "#123456");
  assert.notEqual(nextSectionColor(sections), "#123456");
});

test("une insertion entre deux sections choisit une couleur distincte des voisines", () => {
  const sections: TrackSection[] = [
    { label: "Intro", startBar: 1, endBar: 8, color: SECTION_COLORS[0] },
    { label: "Refrain", startBar: 17, endBar: 24, color: SECTION_COLORS[1] },
  ];
  const insertedColor = sectionColorForRange(sections, 9);
  assert.notEqual(insertedColor, SECTION_COLORS[0]);
  assert.notEqual(insertedColor, SECTION_COLORS[1]);
});
