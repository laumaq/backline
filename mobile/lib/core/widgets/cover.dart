import 'package:flutter/material.dart';


/// "Cover" générée pour un morceau : dégradé déterministe dérivé du titre
/// + initiale. Remplace avantageusement une pochette (l'app n'en a pas).
class TrackCover extends StatelessWidget {
  final String title;
  final double size;
  final IconData icon;
  const TrackCover({
    super.key,
    required this.title,
    this.size = 56,
    this.icon = Icons.music_note,
  });

  static LinearGradient gradientFor(String title) {
    var h = 0;
    for (final c in title.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    // Teintes chaudes (ambre/orange/rouge/ocres) pour coller à la marque.
    const hues = [38.0, 24.0, 12.0, 46.0, 32.0, 8.0];
    final hue = hues[h % hues.length];
    final hue2 = (hue + 18 + (h % 3) * 8) % 360;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        HSLColor.fromAHSL(1, hue, 0.65, 0.32).toColor(),
        HSLColor.fromAHSL(1, hue2, 0.7, 0.2).toColor(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final initial = title.isEmpty ? '?' : title.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradientFor(title),
        borderRadius: BorderRadius.circular(size * 0.18),
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: Colors.black.withValues(alpha: 0.75),
            fontFamily: 'SpaceGrotesk',
            fontWeight: FontWeight.w700,
            fontSize: size * 0.42,
          ),
        ),
      ),
    );
  }
}

/// Pastille ronde avec icône (agenda, types d'événement…).
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

/// Pastille date style agenda (jour + mois empilés).
class DateBadge extends StatelessWidget {
  final DateTime date;
  final Color color;
  const DateBadge({super.key, required this.date, required this.color});

  @override
  Widget build(BuildContext context) {
    const months = [
      'JAN', 'FÉV', 'MAR', 'AVR', 'MAI', 'JUIN',
      'JUIL', 'AOÛT', 'SEP', 'OCT', 'NOV', 'DÉC',
    ];
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        children: [
          Text(
            '${date.day}',
            style: TextStyle(
              color: color,
              fontFamily: 'SpaceGrotesk',
              fontWeight: FontWeight.w700,
              fontSize: 20,
              height: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            months[date.month - 1],
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}
