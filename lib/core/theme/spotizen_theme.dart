import 'package:flutter/material.dart';
import '../models/settings_models.dart';

class SpotizenColors {
  final Color background;
  final Color sidebar;
  final Color card;
  final Color elevated;
  final Color border;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  const SpotizenColors({
    required this.background,
    required this.sidebar,
    required this.card,
    required this.elevated,
    required this.border,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
  });

  static SpotizenColors fromSettings(AppSettings settings) {
    final accent = settings.redAccent.color;
    if (settings.amoledMode) {
      return SpotizenColors(
        background: const Color(0xFF000000),
        sidebar: const Color(0xFF060608),
        card: const Color(0xFF0E0E12),
        elevated: const Color(0xFF17171D),
        border: const Color(0xFF1F1F26),
        accent: accent,
        textPrimary: const Color(0xFFFFFFFF),
        textSecondary: const Color(0xFFA1A1AA),
        textMuted: const Color(0xFF71717A),
      );
    }
    if (!settings.darkMode) {
      // Graphite Dark Variant — stays faithful to Red + Dark identity with lighter charcoal lift
      return SpotizenColors(
        background: const Color(0xFF141418),
        sidebar: const Color(0xFF1A1A20),
        card: const Color(0xFF22222A),
        elevated: const Color(0xFF2B2B35),
        border: const Color(0xFF343440),
        accent: accent,
        textPrimary: const Color(0xFFFAFAFA),
        textSecondary: const Color(0xFFB4B4BD),
        textMuted: const Color(0xFF83838E),
      );
    }
    return SpotizenColors(
      background: const Color(0xFF0A0A0C),
      sidebar: const Color(0xFF101014),
      card: const Color(0xFF17171C),
      elevated: const Color(0xFF212128),
      border: const Color(0xFF272730),
      accent: accent,
      textPrimary: const Color(0xFFFFFFFF),
      textSecondary: const Color(0xFFA1A1AA),
      textMuted: const Color(0xFF71717A),
    );
  }
}

class SpotizenTheme {
  static ThemeData build(AppSettings settings) {
    final c = SpotizenColors.fromSettings(settings);
    final density = settings.compactMode ? VisualDensity.compact : VisualDensity.standard;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      visualDensity: density,
      scaffoldBackgroundColor: c.background,
      canvasColor: c.sidebar,
      dividerColor: c.border,
      colorScheme: ColorScheme.dark(
        primary: c.accent,
        onPrimary: Colors.white,
        secondary: c.accent,
        onSecondary: Colors.white,
        surface: c.card,
        onSurface: c.textPrimary,
        error: const Color(0xFFFF453A),
        outline: c.border,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.background,
        foregroundColor: c.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: c.card,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.border, width: 0.7),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.elevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.sidebar,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.elevated,
        contentTextStyle: TextStyle(color: c.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.border,
        thumbColor: Colors.white,
        overlayColor: c.accent.withValues(alpha: 0.2),
        trackHeight: 3.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.white : c.textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? c.accent : c.elevated,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.elevated,
        hintStyle: TextStyle(color: c.textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.elevated,
        selectedColor: c.accent,
        labelStyle: TextStyle(color: c.textPrimary, fontSize: 13),
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}
