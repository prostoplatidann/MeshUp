import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_settings.dart';
import '../models/mesh_models.dart';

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

class MarkVisualStyle {
  final Color background;
  final Color border;
  final Color foreground;
  final Color subscript;
  final Color? dotColor;

  const MarkVisualStyle({
    required this.background,
    required this.border,
    required this.foreground,
    required this.subscript,
    this.dotColor,
  });
}

class MeshTheme {
  static const Color markFive = Color(0xFF10B981);
  static const Color markThree = Color(0xFFF59E0B);
  static const Color markTwo = Color(0xFFEF4444);

  /// Soft periwinkle frame used to outline «today / tomorrow» day blocks
  /// (matches official dark MESH diary aesthetic).
  static const Color defaultDarkFrame = Color(0xFF7B8BF5);
  static const Color defaultLightFrame = Color(0xFF4F6EF7);

  static const Map<ThemePresetId, MeshPalette> presets = {
    ThemePresetId.coal: MeshPalette(
      id: ThemePresetId.coal,
      label: 'Угольный',
      brightness: Brightness.dark,
      bg: Color(0xFF0B0C0F),
      surface1: Color(0xFF17191F),
      surface2: Color(0xFF22252E),
      surface3: Color(0xFF2E323E),
      border: Color(0xFF2A2E39),
      textPrimary: Color(0xFFF3F4F6),
      textSecondary: Color(0xFF9CA3AF),
      defaultAccent: Color(0xFF3B6EF6),
    ),
    ThemePresetId.graphite: MeshPalette(
      id: ThemePresetId.graphite,
      label: 'Графит',
      brightness: Brightness.dark,
      bg: Color(0xFF12141A),
      surface1: Color(0xFF1D2028),
      surface2: Color(0xFF282C37),
      surface3: Color(0xFF343947),
      border: Color(0xFF323745),
      textPrimary: Color(0xFFF3F4F6),
      textSecondary: Color(0xFFA3AAB8),
      defaultAccent: Color(0xFF5578EE),
    ),
    ThemePresetId.midnight: MeshPalette(
      id: ThemePresetId.midnight,
      label: 'Полночь',
      brightness: Brightness.dark,
      bg: Color(0xFF0A1020),
      surface1: Color(0xFF131B2E),
      surface2: Color(0xFF1C2740),
      surface3: Color(0xFF273554),
      border: Color(0xFF283655),
      textPrimary: Color(0xFFF1F5F9),
      textSecondary: Color(0xFF94A3B8),
      defaultAccent: Color(0xFF5C7CFA),
    ),
    ThemePresetId.amoled: MeshPalette(
      id: ThemePresetId.amoled,
      label: 'AMOLED',
      brightness: Brightness.dark,
      bg: Color(0xFF000000),
      surface1: Color(0xFF111216),
      surface2: Color(0xFF1B1D23),
      surface3: Color(0xFF262932),
      border: Color(0xFF262932),
      textPrimary: Color(0xFFF4F4F5),
      textSecondary: Color(0xFFA1A1AA),
      defaultAccent: Color(0xFF4F74F3),
    ),
    ThemePresetId.warm: MeshPalette(
      id: ThemePresetId.warm,
      label: 'Тёплый сланец',
      brightness: Brightness.dark,
      bg: Color(0xFF131110),
      surface1: Color(0xFF1F1C19),
      surface2: Color(0xFF2B2723),
      surface3: Color(0xFF38332E),
      border: Color(0xFF38332E),
      textPrimary: Color(0xFFF5F3F0),
      textSecondary: Color(0xFFB0A89F),
      defaultAccent: Color(0xFF7C6CF0),
    ),
    ThemePresetId.light: MeshPalette(
      id: ThemePresetId.light,
      label: 'Светлая МЭШ',
      brightness: Brightness.light,
      bg: Color(0xFFF2F4F8),
      surface1: Color(0xFFFFFFFF),
      surface2: Color(0xFFF0F3F8),
      surface3: Color(0xFFE4E9F2),
      border: Color(0xFFE2E7F0),
      textPrimary: Color(0xFF111827),
      textSecondary: Color(0xFF64748B),
      defaultAccent: Color(0xFF2563EB),
    ),
  };

  static const List<Color> accentSwatches = [
    Color(0xFF2563EB),
    Color(0xFF3B6EF6),
    Color(0xFF5C7CFA),
    Color(0xFF7C6CF0),
    Color(0xFF8B5CF6),
    Color(0xFF10B981),
    Color(0xFF06B6D4),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
  ];

  /// Curated dark-mode card/block fill colors.
  static const List<Color> darkBlockFillSwatches = [
    Color(0xFF141519),
    Color(0xFF191B20),
    Color(0xFF1E2128),
    Color(0xFF23262F),
    Color(0xFF151E30),
    Color(0xFF1B1929),
    Color(0xFF152220),
    Color(0xFF231E1B),
  ];

  /// Curated light-mode card/block fill colors.
  static const List<Color> lightBlockFillSwatches = [
    Color(0xFFFFFFFF),
    Color(0xFFF8FAFC),
    Color(0xFFF1F5F9),
    Color(0xFFEEF2FF),
    Color(0xFFECFDF5),
    Color(0xFFFFFBEB),
    Color(0xFFFAF5FF),
    Color(0xFFFDF2F8),
  ];

  /// Curated regular block border swatches.
  static const List<Color> blockBorderSwatches = [
    Color(0xFF2A2E39),
    Color(0xFF3A4050),
    Color(0xFF4B5563),
    Color(0xFF3B4F7A),
    Color(0xFF4C3D75),
    Color(0xFF2B5B52),
    Color(0xFF6B5335),
    Color(0xFFCBD5E1),
  ];

  /// Curated highlight frame swatches for today's marks / assignments blocks.
  static const List<Color> frameSwatches = [
    Color(0xFF7B8BF5), // MESH calm periwinkle
    Color(0xFF3B6EF6), // Classic blue
    Color(0xFF38BDF8), // Sky
    Color(0xFF8B5CF6), // Violet
    Color(0xFF10B981), // Emerald
    Color(0xFF14B8A6), // Teal
    Color(0xFFF59E0B), // Amber
    Color(0xFFF43F5E), // Rose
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

  /// Effective background color of content blocks/cards.
  static Color blockFillFor(AppSettings settings) {
    final p = paletteFor(settings);
    if (settings.customBlockColor != null) {
      return Color(settings.customBlockColor!);
    }
    return p.surface1;
  }

  /// Effective border color for non-highlighted blocks (`Colors.transparent` when borderless).
  static Color blockBorderFor(AppSettings settings) {
    final p = paletteFor(settings);
    final custom = settings.customBlockBorderColor;
    if (custom != null) {
      if (custom == AppSettings.borderlessSentinel) return Colors.transparent;
      return Color(custom);
    }
    return p.border;
  }

  static Color? frameColor(AppSettings settings, BlockFrameRule? rule) {
    if (rule == null) return null;
    if (rule.color != null) return Color(rule.color!);
    return paletteFor(settings).brightness == Brightness.dark
        ? defaultDarkFrame
        : defaultLightFrame;
  }

  static Color? frameFor(
          AppSettings settings, FrameTarget target, DateTime? day,
          {required DateTime now,
          int? number,
          String title = '',
          String startTime = '',
          bool active = false}) =>
      frameColor(
          settings,
          BlockFrameRule.match(settings.blockFrameRules, target, day,
              now: now,
              number: number,
              title: title,
              startTime: startTime,
              active: active));

  static RoundedRectangleBorder blockShape(AppSettings settings,
      {Color? frame, double? radiusOverride}) {
    final radius = (radiusOverride ?? settings.cardRadius).clamp(10.0, 26.0);
    final w = settings.blockBorderWidth.clamp(0.8, 3.0);
    if (frame != null) {
      return RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: frame, width: w));
    }
    final borderColor = blockBorderFor(settings);
    if (borderColor.a == 0) {
      return RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide.none,
      );
    }
    final regularWidth =
        settings.customBlockBorderColor != null ? w : 1.0;
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor, width: regularWidth),
    );
  }

  /// Resolves visual colors for a real mark tile, honoring [colorizeMarks].
  /// When [colorizeMarks] is false, renders calm neutral tiles matching official «Дневник МЭШ».
  static MarkVisualStyle styleForRealMark(
    ColorScheme cs,
    MarkItem mark, {
    required bool colorizeMarks,
  }) {
    if (!colorizeMarks) {
      final pointDot = mark.isPoint
          ? (mark.isPointExpired ? markTwo : markThree)
          : (mark.hasCorrection ? cs.primary : null);
      final controlBorder = mark.isExam
          ? markTwo.withValues(alpha: 0.55)
          : cs.outline;
      return MarkVisualStyle(
        background: cs.surfaceContainerHigh,
        border: controlBorder,
        foreground: cs.onSurface,
        subscript: cs.onSurfaceVariant,
        dotColor: pointDot,
      );
    }

    Color base;
    if (mark.isPoint) {
      base = mark.isPointExpired ? markTwo : markThree;
    } else {
      switch (mark.numericValue) {
        case 5:
          base = markFive;
        case 4:
          base = cs.primary;
        case 3:
          base = markThree;
        case 2:
          base = markTwo;
        default:
          base = cs.onSurfaceVariant;
      }
    }

    return MarkVisualStyle(
      background: base.withValues(alpha: 0.14),
      border: base.withValues(alpha: mark.isExam ? 0.65 : 0.36),
      foreground: base,
      subscript: base.withValues(alpha: 0.85),
      dotColor: mark.isPoint
          ? base
          : (mark.hasCorrection ? base : null),
    );
  }

  /// Resolves foreground/background accent color for GPA badges, honoring [colorizeAverages].
  static Color colorForAverage(
    ColorScheme cs,
    double avg, {
    required bool colorizeAverages,
  }) {
    if (avg <= 0 || !colorizeAverages) return cs.onSurface;
    if (avg >= 4.5) return markFive;
    if (avg >= 3.5) return cs.primary;
    if (avg >= 2.5) return markThree;
    return markTwo;
  }

  static SystemUiOverlayStyle overlayStyleFor(AppSettings settings) {
    final p = paletteFor(settings);
    final isDark = p.brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: p.surface1,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );
  }

  static ThemeData buildTheme(AppSettings settings) {
    final p = paletteFor(settings);
    final accent = accentFor(settings);
    final isDark = p.brightness == Brightness.dark;
    final radius = settings.cardRadius.clamp(10.0, 26.0);

    final blockFill = blockFillFor(settings);
    final blockBorder = blockBorderFor(settings);

    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: accent,
      onPrimary: Colors.white,
      primaryContainer: accent.withValues(alpha: isDark ? 0.20 : 0.12),
      onPrimaryContainer: isDark ? Colors.white : accent,
      secondary: const Color(0xFF8B5CF6),
      onSecondary: Colors.white,
      secondaryContainer:
          const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.20 : 0.11),
      onSecondaryContainer:
          isDark ? const Color(0xFFDDD6FE) : const Color(0xFF5B21B6),
      tertiary: markFive,
      onTertiary: Colors.white,
      error: markTwo,
      onError: Colors.white,
      surface: p.bg,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      surfaceContainerLowest: p.bg,
      surfaceContainerLow: blockFill,
      surfaceContainer: blockFill,
      surfaceContainerHigh: Color.lerp(blockFill, p.surface3, 0.45) ?? p.surface2,
      surfaceContainerHighest: p.surface3,
      outline: blockBorder.a == 0 ? p.border : blockBorder,
      outlineVariant: p.border.withValues(alpha: 0.6),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface1,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: overlayStyleFor(settings),
      ),
      cardTheme: CardThemeData(
        color: blockFill,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: blockShape(settings),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface1,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius + 2),
          side: BorderSide(color: p.border),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: accent,
        unselectedLabelColor: p.textSecondary,
        indicatorColor: accent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        backgroundColor: p.surface1,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accent.withValues(alpha: isDark ? 0.18 : 0.12),
        labelBehavior: settings.showNavLabels
            ? NavigationDestinationLabelBehavior.alwaysShow
            : NavigationDestinationLabelBehavior.onlyShowSelected,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? accent : p.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected ? accent : p.textSecondary,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface1,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius + 6)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface1,
        selectedColor: accent.withValues(alpha: isDark ? 0.22 : 0.14),
        side: BorderSide(color: p.border),
        labelStyle: TextStyle(color: p.textPrimary, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? p.surface2 : const Color(0xFF1E293B),
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
