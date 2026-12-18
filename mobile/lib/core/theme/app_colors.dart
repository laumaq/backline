import 'package:flutter/material.dart';

/// Palette « Soleil noir » — sombre chaud, accent ambre.
/// Un seul accent vif (ambre), le reste est neutre chaud.
abstract final class AppColors {
  // Fonds — near-black chaud, paliers de surface M3 (pas d'ombres)
  static const background = Color(0xFF0D0B09);
  static const surfaceContainerLowest = Color(0xFF0D0B09);
  static const surfaceContainerLow = Color(0xFF161310);
  static const surfaceContainer = Color(0xFF1E1A16);
  static const surfaceContainerHigh = Color(0xFF282320);
  static const surfaceContainerHighest = Color(0xFF332E29);

  // Accent — ambre "soleil noir"
  static const primary = Color(0xFFFFB224);
  static const onPrimary = Color(0xFF231803);
  static const primaryContainer = Color(0xFF4A3405);
  static const onPrimaryContainer = Color(0xFFFFDFA6);

  // Secondaire — orange profond (dégradés, waveform jouée…)
  static const secondary = Color(0xFFFF8A3D);
  static const onSecondary = Color(0xFF2B1202);
  static const secondaryContainer = Color(0xFF5A2A0E);
  static const onSecondaryContainer = Color(0xFFFFD4B8);

  // Texte — blanc cassé chaud
  static const onSurface = Color(0xFFF4EFE7);
  static const onSurfaceVariant = Color(0xFFB9B0A2);
  static const outline = Color(0xFF3B342C);
  static const outlineVariant = Color(0xFF2A2521);

  // Sémantique
  static const error = Color(0xFFFF6E6E);
  static const onError = Color(0xFF2B0A0A);
  static const success = Color(0xFF4ADE80);
  static const warning = Color(0xFFFFB224); // = accent
  static const muted = Color(0xFF8A8177);

  /// Dégradé marque : ambre -> orange profond (covers, playhead, hero).
  static const sunGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFC94D), Color(0xFFFF8A3D)],
  );
}

/// Couleurs sémantiques hors ColorScheme (statuts, kinds) accessibles via
/// `Theme.of(context).extension<BacklineTheme>()!`.
class BacklineTheme extends ThemeExtension<BacklineTheme> {
  final Color success;
  final Color warning;
  final Color danger;
  final Color muted;
  final Color recordRed;
  final Color trackDraft;
  final Color trackInProgress;
  final Color trackValidated;
  final Color trackSetReady;

  const BacklineTheme({
    required this.success,
    required this.warning,
    required this.danger,
    required this.muted,
    required this.recordRed,
    required this.trackDraft,
    required this.trackInProgress,
    required this.trackValidated,
    required this.trackSetReady,
  });

  static const dark = BacklineTheme(
    success: AppColors.success,
    warning: AppColors.warning,
    danger: AppColors.error,
    muted: AppColors.muted,
    recordRed: Color(0xFFE5484D),
    trackDraft: Color(0xFF8A8177),
    trackInProgress: Color(0xFFFFB224),
    trackValidated: Color(0xFF4ADE80),
    trackSetReady: Color(0xFFFF8A3D),
  );

  /// Couleur d'un statut de morceau (tracks.status).
  static Color statusColor(String? status, BacklineTheme t) => switch (status) {
    'in_progress' => t.trackInProgress,
    'validated' => t.trackValidated,
    'set_ready' => t.trackSetReady,
    _ => t.trackDraft,
  };

  @override
  ThemeExtension<BacklineTheme> copyWith({
    Color? success,
    Color? warning,
    Color? danger,
    Color? muted,
    Color? recordRed,
    Color? trackDraft,
    Color? trackInProgress,
    Color? trackValidated,
    Color? trackSetReady,
  }) => BacklineTheme(
    success: success ?? this.success,
    warning: warning ?? this.warning,
    danger: danger ?? this.danger,
    muted: muted ?? this.muted,
    recordRed: recordRed ?? this.recordRed,
    trackDraft: trackDraft ?? this.trackDraft,
    trackInProgress: trackInProgress ?? this.trackInProgress,
    trackValidated: trackValidated ?? this.trackValidated,
    trackSetReady: trackSetReady ?? this.trackSetReady,
  );

  @override
  ThemeExtension<BacklineTheme> lerp(ThemeExtension<BacklineTheme>? other, double t) =>
      other is BacklineTheme ? BacklineTheme(
        success: Color.lerp(success, other.success, t)!,
        warning: Color.lerp(warning, other.warning, t)!,
        danger: Color.lerp(danger, other.danger, t)!,
        muted: Color.lerp(muted, other.muted, t)!,
        recordRed: Color.lerp(recordRed, other.recordRed, t)!,
        trackDraft: Color.lerp(trackDraft, other.trackDraft, t)!,
        trackInProgress: Color.lerp(trackInProgress, other.trackInProgress, t)!,
        trackValidated: Color.lerp(trackValidated, other.trackValidated, t)!,
        trackSetReady: Color.lerp(trackSetReady, other.trackSetReady, t)!,
      ) : this;
}
