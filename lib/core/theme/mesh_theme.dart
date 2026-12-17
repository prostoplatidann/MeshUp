import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_settings.dart';
import '../models/mesh_models.dart';

/// Design-system typography families bundled in `assets/fonts`.
class MeshFonts {
  static const String display = 'Manrope';
  static const String body = 'Inter';
  static const String mono = 'IBM Plex Mono';
}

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
  final Color secondary;
  final Color tertiary;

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
    required this.secondary,
    required this.tertiary,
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
  // Calm, warm status tones shared by both day and night surfaces.
  static const Color markFive = Color(0xFF8FC79A);
  static const Color markThree = Color(0xFFE7B874);
  static const Color markTwo = Color(0xFFE98989);

  /// Use an opaque tint so contrast stays predictable on gradient cards.
  static ({Color background, Color foreground}) tagColors(
    Color accent, Color surface,
  ) {
    final background = Color.alphaBlend(accent.withValues(alpha: 0.14), surface);
    final luminance = background.computeLuminance();
    final target = luminance >= 0.18 ? Colors.black : Colors.white;
    for (var step = 0; step < 10; step++) {
      final ink = Color.lerp(accent.withValues(alpha: 1), target, step / 10)!;
      final ratio = (ink.computeLuminance() + 0.05) / (luminance + 0.05);
      if (ratio >= 4.5 || ratio <= 1 / 4.5) {
        return (background: background, foreground: ink);
      }
    }
    return (background: background, foreground: target);
  }

  static const Color inkOnLight = Color(0xFF181512);
  static const Color paper = Color(0xFFF7F4EF);

  /// Soft warm frame used to outline «today / tomorrow» day blocks.
  static const Color defaultDarkFrame = Color(0xFFE7B874);
  static const Color defaultLightFrame = Color(0xFF95002A);

  static const Map<ThemePresetId, MeshPalette> presets = {
    ThemePresetId.coal: MeshPalette(
      id: ThemePresetId.coal,
      label: 'Тёплый уголь',
      brightness: Brightness.dark,
      bg: Color(0xFF141210),
      surface1: Color(0xFF26221F),
      surface2: Color(0xFF302B27),
      surface3: Color(0xFF3D3732),
      border: Color(0xFF2D2824),
      textPrimary: Color(0xFFF5F2EC),
      textSecondary: Color(0xFFA8A096),
      defaultAccent: Color(0xFFF7F4EF),
      secondary: Color(0xFFE7B874),
      tertiary: Color(0xFF9CC5A1),
    ),
    ThemePresetId.graphite: MeshPalette(
      id: ThemePresetId.graphite,
      label: 'Графит',
      brightness: Brightness.dark,
      bg: Color(0xFF0F1012),
      surface1: Color(0xFF1B1D20),
      surface2: Color(0xFF25282C),
      surface3: Color(0xFF303439),
      border: Color(0xFF2B2E33),
      textPrimary: Color(0xFFF3F3F1),
      textSecondary: Color(0xFFA2A7AE),
      defaultAccent: Color(0xFFE8E2D8),
      secondary: Color(0xFFD6A96C),
      tertiary: Color(0xFF93B9A0),
    ),
    ThemePresetId.midnight: MeshPalette(
      id: ThemePresetId.midnight,
      label: 'Полночь',
      brightness: Brightness.dark,
      bg: Color(0xFF0A101E),
      surface1: Color(0xFF151D30),
      surface2: Color(0xFF1F2940),
      surface3: Color(0xFF2A3652),
      border: Color(0xFF25304A),
      textPrimary: Color(0xFFF0F5FB),
      textSecondary: Color(0xFF98A8BF),
      defaultAccent: Color(0xFFBFD0F2),
      secondary: Color(0xFFD9B37A),
      tertiary: Color(0xFF9BC6B4),
    ),
    ThemePresetId.amoled: MeshPalette(
      id: ThemePresetId.amoled,
      label: 'AMOLED',
      brightness: Brightness.dark,
      bg: Color(0xFF000000),
      surface1: Color(0xFF12100E),
      surface2: Color(0xFF1C1916),
      surface3: Color(0xFF282420),
      border: Color(0xFF24201C),
      textPrimary: Color(0xFFF5F2EC),
      textSecondary: Color(0xFFA39B91),
      defaultAccent: Color(0xFFE7B874),
      secondary: Color(0xFFE7B874),
      tertiary: Color(0xFF9CC5A1),
    ),
    ThemePresetId.warm: MeshPalette(
      id: ThemePresetId.warm,
      label: 'Тёплый сланец',
      brightness: Brightness.dark,
      bg: Color(0xFF17130F),
      surface1: Color(0xFF241E18),
      surface2: Color(0xFF30271E),
      surface3: Color(0xFF3D3227),
      border: Color(0xFF3A2F23),
      textPrimary: Color(0xFFF7F0E5),
      textSecondary: Color(0xFFBFB1A0),
      defaultAccent: Color(0xFFF0D2A4),
      secondary: Color(0xFFE7B874),
      tertiary: Color(0xFFA9C9A4),
    ),
    ThemePresetId.light: MeshPalette(
      id: ThemePresetId.light,
      label: 'Светлая МЭШ',
      brightness: Brightness.light,
      bg: Color(0xFFFAFAFA),
      surface1: Color(0xFFFFFFFF),
      surface2: Color(0xFFF4F4F5),
      surface3: Color(0xFFE4E4E7),
      border: Color(0xFFE4E4E7),
      textPrimary: Color(0xFF18181B),
      textSecondary: Color(0xFF52525B),
      defaultAccent: Color(0xFF95002A),
      secondary: Color(0xFF006A63),
      tertiary: Color(0xFF2F6E4F),
    ),
  };

  /// Curated accent swatches tuned for the warm dark surfaces. In light mode
  /// [buildTheme] automatically deepens light accents so contrast is preserved.
  static const List<Color> accentSwatches = [
    Color(0xFFF7F4EF), // warm cream
    Color(0xFFE7B874), // honey amber
    Color(0xFF9CC5A1), // sage
    Color(0xFF8FB9E8), // sky
    Color(0xFFB9A6E8), // lilac
    Color(0xFFE9A48F), // peach
    Color(0xFFE9A2B4), // rose
    Color(0xFF8FD1C0), // mint
    Color(0xFFD7C2A0), // sand
    Color(0xFF6F93F2), // classic blue
  ];

  /// Curated dark-mode card/block fill colors.
  static const List<Color> darkBlockFillSwatches = [
    Color(0xFF26221F),
    Color(0xFF1D1A18),
    Color(0xFF2B2520),
    Color(0xFF302418),
    Color(0xFF1E2B22),
    Color(0xFF1D2633),
    Color(0xFF2A2229),
    Color(0xFF322A24),
  ];

  /// Curated light-mode card/block fill colors.
  static const List<Color> lightBlockFillSwatches = [
    Color(0xFFFFFFFF),
    Color(0xFFF4F4F5),
    Color(0xFFFAF5F4),
    Color(0xFFFFF4E5),
    Color(0xFFF1F7F2),
    Color(0xFFEEF4FA),
    Color(0xFFF6F0FA),
    Color(0xFFFDF2F4),
  ];

  /// Curated regular block border swatches.
  static const List<Color> blockBorderSwatches = [
    Color(0xFF2D2824),
    Color(0xFF3D3732),
    Color(0xFF4A423B),
    Color(0xFF6B5335),
    Color(0xFF2B5B52),
    Color(0xFF4C3D75),
    Color(0xFF3B4F7A),
    Color(0xFFCBD5E1),
  ];

  /// Curated highlight frame swatches for today's marks / assignments blocks.
  static const List<Color> frameSwatches = [
    Color(0xFFE7B874), // honey amber
    Color(0xFF9CC5A1), // sage
    Color(0xFF8FB9E8), // sky
    Color(0xFFB9A6E8), // lilac
    Color(0xFFE98989), // coral
    Color(0xFFE9A2B4), // rose
    Color(0xFF8FD1C0), // mint
    Color(0xFFF7F4EF), // warm cream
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
    final custom = settings.customBlockBorderColor;
    if (custom != null) {
      if (custom == AppSettings.borderlessSentinel) return Colors.transparent;
      return Color(custom);
    }
    return Colors.transparent;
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
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor, width: w),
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
      systemNavigationBarColor: p.bg,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );
  }

  /// Text/icon color that stays readable on top of [background].
  static Color onColor(Color background) =>
      background.computeLuminance() > 0.35 ? inkOnLight : Colors.white;

  /// Keeps user-selected accents readable against the active surface.
  static Color accessibleAccent(Color accent, Brightness brightness) {
    final lum = accent.computeLuminance();
    if (brightness == Brightness.dark) {
      if (lum >= 0.26) return accent;
      return Color.lerp(accent, Colors.white, 0.42) ?? accent;
    }
    if (lum <= 0.22) return accent;
    return Color.lerp(accent, Colors.black, 0.52) ?? accent;
  }

  static TextTheme _textTheme(MeshPalette p) {
    final primary = p.textPrimary;
    final secondary = p.textSecondary;
    TextStyle display(double size, double height, FontWeight weight,
            double letterSpacing) =>
        TextStyle(
          fontFamily: MeshFonts.display,
          fontSize: size,
          height: height / size,
          fontWeight: weight,
          letterSpacing: letterSpacing,
          color: primary,
        );
    TextStyle body(double size, double height, FontWeight weight,
            Color color, [double letterSpacing = 0]) =>
        TextStyle(
          fontFamily: MeshFonts.body,
          fontSize: size,
          height: height / size,
          fontWeight: weight,
          letterSpacing: letterSpacing,
          color: color,
        );

    return TextTheme(
      displayLarge: display(36, 42, FontWeight.w800, -0.5),
      displayMedium: display(32, 38, FontWeight.w800, -0.4),
      displaySmall: display(28, 34, FontWeight.w800, -0.4),
      headlineLarge: display(24, 30, FontWeight.w700, -0.3),
      headlineMedium: display(20, 26, FontWeight.w700, -0.2),
      headlineSmall: display(18, 24, FontWeight.w700, -0.1),
      titleLarge: display(17, 22, FontWeight.w700, -0.1),
      titleMedium: display(15, 20, FontWeight.w700, 0),
      titleSmall: display(14, 18, FontWeight.w600, 0),
      bodyLarge: body(15, 22, FontWeight.w400, primary),
      bodyMedium: body(14, 20, FontWeight.w400, primary),
      bodySmall: body(12, 16, FontWeight.w400, secondary, 0.1),
      labelLarge: body(14, 18, FontWeight.w600, primary),
      labelMedium: body(12, 16, FontWeight.w600, secondary, 0.2),
      labelSmall: body(11, 14, FontWeight.w600, secondary, 0.3),
    );
  }

  static ThemeData buildTheme(AppSettings settings) {
    final p = paletteFor(settings);
    final isDark = p.brightness == Brightness.dark;
    final radius = settings.cardRadius.clamp(10.0, 26.0);

    final accentRaw = accentFor(settings);
    final accent = accessibleAccent(accentRaw, p.brightness);
    final onAccent = onColor(accent);
    final secondary = p.secondary;
    final onSecondary = onColor(secondary);
    final tertiary = p.tertiary;
    final onTertiary = onColor(tertiary);
    final error = isDark ? const Color(0xFFFCA5A5) : const Color(0xFFBA1A1A);
    final onError = isDark ? const Color(0xFF450A0A) : Colors.white;

    final blockFill = blockFillFor(settings);
    final blockBorder = blockBorderFor(settings);
    final outline = blockBorder.a == 0 ? p.border : blockBorder;
    final surfaceHigh =
        Color.lerp(blockFill, p.surface3, 0.45) ?? p.surface2;

    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accent.withValues(alpha: isDark ? 0.18 : 0.11),
      onPrimaryContainer: accent,
      secondary: secondary,
      onSecondary: onSecondary,
      secondaryContainer: secondary.withValues(alpha: isDark ? 0.18 : 0.12),
      onSecondaryContainer: isDark ? Color.lerp(secondary, Colors.white, 0.35)! : secondary,
      tertiary: tertiary,
      onTertiary: onTertiary,
      error: error,
      onError: onError,
      surface: p.bg,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      surfaceContainerLowest: isDark
          ? (p.id == ThemePresetId.amoled ? Colors.black : p.bg)
          : p.bg,
      surfaceContainerLow: blockFill,
      surfaceContainer: blockFill,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: p.surface3,
      outline: outline,
      outlineVariant: p.border.withValues(alpha: isDark ? 0.85 : 0.9),
    );

    final textTheme = _textTheme(p);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final buttonText = TextStyle(
      fontFamily: MeshFonts.body,
      fontSize: 14.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      fontFamily: MeshFonts.body,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      textTheme: textTheme,
      primaryTextTheme: textTheme.apply(
        bodyColor: p.textPrimary,
        displayColor: p.textPrimary,
      ),
      iconTheme: IconThemeData(color: p.textSecondary, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 60,
        titleSpacing: 16,
        titleTextStyle: TextStyle(
          fontFamily: MeshFonts.display,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: p.textPrimary,
        ),
        systemOverlayStyle: overlayStyleFor(settings),
      ),
      cardTheme: CardThemeData(
        color: blockFill,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: blockShape(settings),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface2,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: MeshFonts.display,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: p.textPrimary,
        ),
        contentTextStyle: TextStyle(
          fontFamily: MeshFonts.body,
          fontSize: 14,
          height: 1.45,
          color: p.textSecondary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface1,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius + 2)),
          side: BorderSide(color: p.border),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface2,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border),
        ),
        textStyle: TextStyle(
          fontFamily: MeshFonts.body,
          fontSize: 14,
          color: p.textPrimary,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          disabledBackgroundColor: p.surface2,
          disabledForegroundColor: p.textSecondary,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: buttonShape,
          textStyle: buttonText.copyWith(fontFamily: MeshFonts.display, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.border),
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface1,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(color: p.textSecondary, fontSize: 14),
        labelStyle: TextStyle(color: p.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1),
      listTileTheme: ListTileThemeData(
        iconColor: p.textSecondary,
        textColor: p.textPrimary,
        subtitleTextStyle: TextStyle(
          fontFamily: MeshFonts.body,
          fontSize: 12.5,
          color: p.textSecondary,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.textPrimary,
        unselectedLabelColor: p.textSecondary,
        indicatorColor: accent,
        dividerColor: p.border,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: isDark ? (p.id == ThemePresetId.amoled ? Colors.black : p.bg) : p.surface1,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        labelBehavior: settings.showNavLabels
            ? NavigationDestinationLabelBehavior.alwaysShow
            : NavigationDestinationLabelBehavior.onlyShowSelected,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: MeshFonts.body,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.textPrimary : p.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected ? p.textPrimary : p.textSecondary,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface1,
        selectedColor: p.surface3,
        disabledColor: p.surface2,
        side: BorderSide(color: p.border),
        labelStyle: TextStyle(
          fontFamily: MeshFonts.body,
          color: p.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: MeshFonts.body,
          color: p.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        checkmarkColor: accent,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
          side: WidgetStatePropertyAll(BorderSide(color: p.border)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? p.surface3
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? p.textPrimary
                : p.textSecondary,
          ),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontFamily: MeshFonts.body,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return p.surface2;
          if (states.contains(WidgetState.selected)) {
            return accent.withValues(alpha: isDark ? 0.40 : 0.32);
          }
          return p.surface3;
        }),
        trackOutlineColor:
            const WidgetStatePropertyAll<Color>(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return p.textSecondary;
          if (states.contains(WidgetState.selected)) return accent;
          return p.textSecondary;
        }),
        overlayColor:
            WidgetStatePropertyAll<Color>(accent.withValues(alpha: 0.12)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: p.surface2,
        circularTrackColor: p.surface2,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? p.surface3 : const Color(0xFF18181B),
        contentTextStyle: TextStyle(
          fontFamily: MeshFonts.body,
          color: isDark ? p.textPrimary : Colors.white,
          fontSize: 13.5,
        ),
        actionTextColor: isDark ? secondary : const Color(0xFFF6DFBE),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
