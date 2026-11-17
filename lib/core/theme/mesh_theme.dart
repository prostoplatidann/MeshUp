import 'package:flutter/material.dart';
import '../models/app_settings.dart';

class MeshPalette {
  final ThemePresetId id;
  final String label;
  final Brightness brightness;
  final Color bg;
  final Color surface1;
  final Color surface2;
  final Color surface3;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color defaultAccent;

  const MeshPalette({
    required this.id,
    required this.label,
    required this.brightness,
    required this.bg,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.defaultAccent,
  });
}

class MeshTheme {
  static const Map<ThemePresetId, MeshPalette> presets = {
    ThemePresetId.coal: MeshPalette(
      id: ThemePresetId.coal,
      label: 'Угольный',
      brightness: Brightness.dark,
      bg: Color(0xFF09090B),
      surface1: Color(0xFF1E1E22),
      surface2: Color(0xFF2D2D32),
      surface3: Color(0xFF393941),
      border: Color(0xFF35353C),
      textPrimary: Color(0xFFF3F4F6),
      textSecondary: Color(0xFFA1A1AA),
      defaultAccent: Color(0xFF496BE8),
    ),
    ThemePresetId.graphite: MeshPalette(
      id: ThemePresetId.graphite,
      label: 'Графит',
      brightness: Brightness.dark,
      bg: Color(0xFF121318),
      surface1: Color(0xFF1F2128),
      surface2: Color(0xFF2B2E37),
      surface3: Color(0xFF363A45),
      border: Color(0xFF393D49),
      textPrimary: Color(0xFFF3F4F6),
      textSecondary: Color(0xFFA5AAB8),
      defaultAccent: Color(0xFF597BEC),
    ),
    ThemePresetId.midnight: MeshPalette(
      id: ThemePresetId.midnight,
      label: 'Полночь',
      brightness: Brightness.dark,
      bg: Color(0xFF0B1020),
      surface1: Color(0xFF151C30),
      surface2: Color(0xFF1F2943),
      surface3: Color(0xFF2A3656),
      border: Color(0xFF2E3B5C),
      textPrimary: Color(0xFFF1F5F9),
      textSecondary: Color(0xFF94A3B8),
      defaultAccent: Color(0xFF5C7CFA),
    ),
    ThemePresetId.amoled: MeshPalette(
      id: ThemePresetId.amoled,
      label: 'AMOLED',
      brightness: Brightness.dark,
      bg: Color(0xFF000000),
      surface1: Color(0xFF121215),
      surface2: Color(0xFF1E1E24),
      surface3: Color(0xFF282830),
      border: Color(0xFF2D2D36),
      textPrimary: Color(0xFFF4F4F5),
      textSecondary: Color(0xFFA1A1AA),
      defaultAccent: Color(0xFF597BEC),
    ),
    ThemePresetId.warm: MeshPalette(
      id: ThemePresetId.warm,
      label: 'Тёплый сланец',
      brightness: Brightness.dark,
      bg: Color(0xFF141210),
      surface1: Color(0xFF211E1B),
      surface2: Color(0xFF2E2A26),
      surface3: Color(0xFF3A3530),
      border: Color(0xFF3E3833),
      textPrimary: Color(0xFFF5F3F0),
      textSecondary: Color(0xFFB0A89F),
      defaultAccent: Color(0xFF7C6CF0),
    ),
    ThemePresetId.light: MeshPalette(
      id: ThemePresetId.light,
      label: 'Светлая',
      brightness: Brightness.light,
      bg: Color(0xFFF4F6FA),
      surface1: Color(0xFFFFFFFF),
      surface2: Color(0xFFEEF2F8),
      surface3: Color(0xFFE2E8F2),
      border: Color(0xFFD6DEEB),
      textPrimary: Color(0xFF111827),
      textSecondary: Color(0xFF4B5563),
      defaultAccent: Color(0xFF2563EB),
    ),
  };

  static const List<Color> accentSwatches = [
    Color(0xFF496BE8),
    Color(0xFF5C7CFA),
    Color(0xFF7C6CF0),
    Color(0xFF8B5CF6),
    Color(0xFF10B981),
    Color(0xFF06B6D4),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
  ];

  static MeshPalette paletteFor(AppSettings settings) =>
      presets[settings.themePreset] ?? presets[ThemePresetId.coal]!;

  static Color accentFor(AppSettings settings) {
    final p = paletteFor(settings);
    if (settings.customAccentColor != null) {
      return Color(settings.customAccentColor!);
    }
    return p.defaultAccent;
  }

  static ThemeData buildTheme(AppSettings settings) {
    final p = paletteFor(settings);
    final accent = accentFor(settings);
    final isDark = p.brightness == Brightness.dark;

    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: accent,
      onPrimary: Colors.white,
      primaryContainer: accent.withValues(alpha: isDark ? 0.22 : 0.14),
      onPrimaryContainer: isDark ? Colors.white : accent,
      secondary: const Color(0xFF8B5CF6),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.20 : 0.12),
      onSecondaryContainer: isDark ? const Color(0xFFDDD6FE) : const Color(0xFF5B21B6),
      tertiary: const Color(0xFF10B981),
      onTertiary: Colors.white,
      error: const Color(0xFFEF4444),
      onError: Colors.white,
      surface: p.bg,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      surfaceContainerLowest: p.bg,
      surfaceContainerLow: p.surface1,
      surfaceContainer: p.surface1,
      surfaceContainerHigh: p.surface2,
      surfaceContainerHighest: p.surface3,
      outline: p.border,
      outlineVariant: p.border.withValues(alpha: 0.65),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: p.surface1,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.border, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface1,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: p.border),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: accent,
        unselectedLabelColor: p.textSecondary,
        indicatorColor: accent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface1,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accent.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? p.textPrimary : p.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? accent : p.textSecondary,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface1,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface2,
        selectedColor: accent.withValues(alpha: 0.22),
        side: BorderSide(color: p.border),
        labelStyle: TextStyle(color: p.textPrimary, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.surface2,
        contentTextStyle: TextStyle(color: p.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border),
        ),
      ),
    );
  }
}
