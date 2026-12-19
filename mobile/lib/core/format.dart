import 'package:intl/intl.dart';

/// mm:ss
String fmt(double sec) {
  var s = sec < 0 ? 0 : sec.round();
  final m = s ~/ 60;
  final r = s % 60;
  return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
}

/// m:ss ou h:mm:ss
String fmtDuration(double sec) {
  if (!sec.isFinite || sec <= 0) return '0:00';
  final total = sec.round();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
}

/// dd/MM/yyyy (fr-BE)
String frDate(String iso) {
  final d = DateTime.parse(iso);
  return DateFormat('dd/MM/yyyy').format(d);
}

/// mm:ss.cc (précision centième, pour le zoom)
String fmtCs(double sec) {
  var s = sec < 0 ? 0.0 : sec;
  final m = (s ~/ 60);
  final secInt = (s % 60).floor();
  final cs = ((s * 100) % 100).floor();
  return '${m.toString().padLeft(2, '0')}:${secInt.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
}

/// "mm:ss" -> secondes
double tsToSec(String ts) {
  final parts = ts.split(':');
  final m = int.tryParse(parts[0]) ?? 0;
  final s = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
  return (m * 60 + s).toDouble();
}

/// Portage de slugify (web) : minuscules, sans accents, tirets.
String slugify(String input) {
  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'á': 'a',
    'ã': 'a',
    'å': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'í': 'i',
    'ô': 'o',
    'ö': 'o',
    'ó': 'o',
    'õ': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ú': 'u',
    'ç': 'c',
    'ñ': 'n',
    'ÿ': 'y',
  };
  final buf = StringBuffer();
  for (final r in input.trim().toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    buf.write(accents[ch] ?? ch);
  }
  final slug = buf
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final trimmed = slug.length > 60 ? slug.substring(0, 60) : slug;
  return trimmed.isEmpty ? 'track' : trimmed;
}

/// Formate une taille en octets (ex. 12,4 Mo).
String fmtBytes(int bytes) {
  if (bytes < 1024) return '$bytes o';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} Ko';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} Go';
}
