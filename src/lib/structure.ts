import type { TrackSection } from "./types.ts";

export const SECTION_COLORS = [
  "#ef4444",
  "#f97316",
  "#eab308",
  "#22c55e",
  "#06b6d4",
  "#3b82f6",
  "#8b5cf6",
  "#ec4899",
] as const;

const isHexColor = (color: string | undefined): color is string =>
  Boolean(color && /^#[\da-f]{6}$/i.test(color));

export function sectionColorForRange(
  sections: TrackSection[],
  startBar: number
): string {
  const sorted = [...sections].sort((a, b) => a.startBar - b.startBar);
  const previous = [...sorted].reverse().find((section) => section.startBar < startBar);
  const next = sorted.find((section) => section.startBar >= startBar);
  const previousColor = previous?.color;
  const nextColor = next?.color;
  const previousIndex = SECTION_COLORS.indexOf(
    previousColor as (typeof SECTION_COLORS)[number]
  );

  for (let step = 1; step <= SECTION_COLORS.length; step++) {
    const color =
      SECTION_COLORS[(previousIndex + step + SECTION_COLORS.length) % SECTION_COLORS.length];
    if (
      color.toLowerCase() !== previousColor?.toLowerCase() &&
      color.toLowerCase() !== nextColor?.toLowerCase()
    ) {
      return color;
    }
  }
  return SECTION_COLORS[0];
}

export function withSectionColors(sections: TrackSection[]): TrackSection[] {
  const colored: TrackSection[] = [];
  for (const section of sections) {
    let color = isHexColor(section.color)
      ? section.color
      : sectionColorForRange(colored, section.startBar);

    if (color.toLowerCase() === colored[colored.length - 1]?.color?.toLowerCase()) {
      color = sectionColorForRange(colored, section.startBar);
    }

    colored.push({ ...section, color });
  }
  return colored;
}

export function nextSectionColor(sections: TrackSection[]): string {
  const colored = withSectionColors(sections);
  return sectionColorForRange(
    colored,
    colored[colored.length - 1]?.startBar === undefined
      ? 1
      : colored[colored.length - 1].startBar + 1
  );
}

export function sectionColorToRgba(color: string, alpha: number): string {
  const normalized = isHexColor(color) ? color : SECTION_COLORS[0];
  const red = Number.parseInt(normalized.slice(1, 3), 16);
  const green = Number.parseInt(normalized.slice(3, 5), 16);
  const blue = Number.parseInt(normalized.slice(5, 7), 16);
  return `rgba(${red}, ${green}, ${blue}, ${alpha})`;
}
