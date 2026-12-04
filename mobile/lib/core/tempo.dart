// ---------------------------------------------------------------------------
// Tempo & mesures (port Dart de src/lib/tempo.ts côté web)
// ---------------------------------------------------------------------------

class SecRange {
  final double startSec;
  final double endSec;
  const SecRange(this.startSec, this.endSec);
}

/// Mesure/temps (1-based) à partir d'un temps en secondes.
({int bar, int beat, double beatFloat}) measureOf(
  double sec,
  double bpm, {
  double offsetSec = 0,
  int beatsPerBar = 4,
}) {
  final beatDur = 60 / bpm;
  final t = sec - offsetSec < 0 ? 0 : sec - offsetSec;
  final beatIndex = t / beatDur;
  final bar = (beatIndex / beatsPerBar).floor() + 1;
  final beatFloat = (beatIndex % beatsPerBar) + 1;
  return (bar: bar, beat: beatFloat.floor(), beatFloat: beatFloat);
}

/// "M12.3"
String fmtMeasure(
  double sec,
  double bpm, {
  double offsetSec = 0,
  int beatsPerBar = 4,
}) {
  final m = measureOf(sec, bpm, offsetSec: offsetSec, beatsPerBar: beatsPerBar);
  return 'M${m.bar}.${m.beat}';
}

/// Plage de mesures [startBar, endBar) (1-based, fin exclue) -> secondes.
SecRange measureRangeToSeconds(
  int startBar,
  int endBar,
  double bpm, {
  double offsetSec = 0,
  int beatsPerBar = 4,
}) {
  final barDuration = (60 / bpm) * beatsPerBar;
  return SecRange(
    offsetSec + (startBar - 1) * barDuration,
    offsetSec + endBar * barDuration,
  );
}
