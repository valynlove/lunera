import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PointMode;
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'l10n.dart';

const appName = 'Lunera';
const tagline = 'A softer way to grow.';

/// Typed Lunera Deep Twilight Lavender design tokens exposed via [ThemeExtension].
@immutable
class LuneraColors extends ThemeExtension<LuneraColors> {
  const LuneraColors({
    required this.brightness,
    required this.background,
    required this.sectionBackground,
    required this.surface,
    required this.elevatedSurface,
    required this.primary,
    required this.brandLavender,
    required this.secondary,
    required this.powderBlue,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.glassTop,
    required this.glassBottom,
    required this.glassFeaturedTop,
    required this.glassFeaturedBottom,
    required this.glassHighlight,
    required this.glassChrome,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
  });

  final Brightness brightness;
  final Color background;
  final Color sectionBackground;
  final Color surface;
  final Color elevatedSurface;
  final Color primary;
  final Color brandLavender;
  final Color secondary;
  final Color powderBlue;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color glassTop;
  final Color glassBottom;
  final Color glassFeaturedTop;
  final Color glassFeaturedBottom;
  final Color glassHighlight;
  final Color glassChrome;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;

  bool get isDark => true;

  /// Unified Deep Twilight Lavender smoked-glass dark tokens (WCAG AA verified).
  static const dark = LuneraColors(
    brightness: Brightness.dark,
    background: Color(0xFF141223), // Deep twilight canvas
    sectionBackground: Color(0xFF100E1B), // Midnight violet void
    surface: Color(0xFF1B182E), // Soft twilight surface
    elevatedSurface: Color(0xFF24203B), // Raised twilight card surface
    primary: Color(0xFF7A5CE0), // Logo lavender-violet fill (4.74:1 with white)
    brandLavender: Color(0xFFBEA5FA), // Signature luminous lavender (8.18:1)
    secondary: Color(0xFF85C5FA), // Logo sky-ice blue accent (9.34:1)
    powderBlue: Color(0xFF85C5FA),
    textPrimary: Color(0xFFF4F2FC), // Soft lavender-white ink (15.58:1)
    textSecondary: Color(0xFFA7A1C2), // Muted twilight lilac-slate (7.00:1)
    border: Color(0xFF312B50), // Quiet twilight violet hairline border
    glassTop: Color(0xA82A234A), // Semi-transparent frosted glass (~66%)
    glassBottom: Color(0xC217132A), // Deep smoked base (~76%) for AA contrast
    glassFeaturedTop: Color(0xB8342A5E), // Featured glass (~72%)
    glassFeaturedBottom: Color(0xCC1B1633), // Featured smoked base (~80%)
    glassHighlight: Color(0x52D8C8FF), // Crisp thin specular rim
    glassChrome: Color(0xCC151226),
    success: Color(0xFF7AC9A6),
    warning: Color(0xFFE6B87A),
    error: Color(0xFFE88B8B),
    info: Color(0xFF85C5FA),
  );

  /// Retained alias pointing to unified dark palette so no caller breaks.
  static const light = dark;

  @override
  LuneraColors copyWith({
    Brightness? brightness,
    Color? background,
    Color? sectionBackground,
    Color? surface,
    Color? elevatedSurface,
    Color? primary,
    Color? brandLavender,
    Color? secondary,
    Color? powderBlue,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? glassTop,
    Color? glassBottom,
    Color? glassFeaturedTop,
    Color? glassFeaturedBottom,
    Color? glassHighlight,
    Color? glassChrome,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
  }) =>
      LuneraColors(
        brightness: brightness ?? this.brightness,
        background: background ?? this.background,
        sectionBackground: sectionBackground ?? this.sectionBackground,
        surface: surface ?? this.surface,
        elevatedSurface: elevatedSurface ?? this.elevatedSurface,
        primary: primary ?? this.primary,
        brandLavender: brandLavender ?? this.brandLavender,
        secondary: secondary ?? this.secondary,
        powderBlue: powderBlue ?? this.powderBlue,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        border: border ?? this.border,
        glassTop: glassTop ?? this.glassTop,
        glassBottom: glassBottom ?? this.glassBottom,
        glassFeaturedTop: glassFeaturedTop ?? this.glassFeaturedTop,
        glassFeaturedBottom: glassFeaturedBottom ?? this.glassFeaturedBottom,
        glassHighlight: glassHighlight ?? this.glassHighlight,
        glassChrome: glassChrome ?? this.glassChrome,
        success: success ?? this.success,
        warning: warning ?? this.warning,
        error: error ?? this.error,
        info: info ?? this.info,
      );

  @override
  LuneraColors lerp(ThemeExtension<LuneraColors>? other, double t) {
    if (other is! LuneraColors) return this;
    return LuneraColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      sectionBackground:
          Color.lerp(sectionBackground, other.sectionBackground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      elevatedSurface: Color.lerp(elevatedSurface, other.elevatedSurface, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      brandLavender: Color.lerp(brandLavender, other.brandLavender, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      powderBlue: Color.lerp(powderBlue, other.powderBlue, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      glassTop: Color.lerp(glassTop, other.glassTop, t)!,
      glassBottom: Color.lerp(glassBottom, other.glassBottom, t)!,
      glassFeaturedTop:
          Color.lerp(glassFeaturedTop, other.glassFeaturedTop, t)!,
      glassFeaturedBottom:
          Color.lerp(glassFeaturedBottom, other.glassFeaturedBottom, t)!,
      glassHighlight: Color.lerp(glassHighlight, other.glassHighlight, t)!,
      glassChrome: Color.lerp(glassChrome, other.glassChrome, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      info: Color.lerp(info, other.info, t)!,
    );
  }
}

extension LuneraThemeX on BuildContext {
  LuneraColors get lunera =>
      Theme.of(this).extension<LuneraColors>() ?? LuneraColors.dark;
}

/// Unified Deep Twilight Lavender smoked-glass color tokens.
class C {
  static bool get isDark => true;

  static void syncBrightness(Brightness brightness) {
    // Unified single dark theme; kept as no-op for compatibility.
  }

  // Named Deep Twilight Lavender Smoked Glass palette tokens
  static const brandLavender = Color(0xFFBEA5FA);
  static const softPeriwinkle = Color(0xFFA58FF2);
  static const powderBlue = Color(0xFF85C5FA);
  static const cloudWhite = Color(0xFFF4F2FC);
  static const obsidianInk = Color(0xFF100E1B);
  static const lavenderMist = Color(0xFF201C36);
  static const coolGray = Color(0xFF312B50);
  static const softSlate = Color(0xFFA7A1C2);
  static const midnightInk = Color(0xFF100E1B);

  // Canvas & surface steps
  static Color get voidBg => const Color(0xFF100E1B);
  static Color get midnight => const Color(0xFF141223);
  static Color get deepCard => const Color(0xFF1B182E);
  static Color get surface => deepCard;
  static Color get nebula => const Color(0xFF24203B);
  static Color get ink => voidBg;
  static Color get deep => midnight;
  static Color get indigo => nebula;

  // Typography & icons
  static Color get mist => cloudWhite;
  static Color get iconDefault => softSlate;
  static Color get iconActive => brandLavender;
  static Color get iconHighlight => cloudWhite;

  // Brand & semantic accents (WCAG AA verified on twilight surfaces)
  static Color get aurora => const Color(0xFF7A5CE0);
  static Color get lavender => brandLavender;
  static Color get violet => const Color(0xFFD0BEFF);
  static Color get magenta => powderBlue;
  static Color get rose => const Color(0xFFE594B8);
  static Color get coral => const Color(0xFFE6B87A);
  static Color get amber => coral;
  static Color get gold => coral;
  static Color get moonlight => brandLavender;

  // Semantic status colors
  static Color get success => const Color(0xFF7AC9A6);
  static Color get warning => coral;
  static Color get error => const Color(0xFFE88B8B);
  static Color get info => powderBlue;

  // Selective Smoked Glass tokens
  static Color get glassTop => LuneraColors.dark.glassTop;
  static Color get glassBottom => LuneraColors.dark.glassBottom;
  static Color get glassFeaturedTop => LuneraColors.dark.glassFeaturedTop;
  static Color get glassFeaturedBottom => LuneraColors.dark.glassFeaturedBottom;
  static Color get glassHighlight => LuneraColors.dark.glassHighlight;
  static Color get glassChrome => LuneraColors.dark.glassChrome;
  static Color get border => LuneraColors.dark.border;

  static Color get lagoon => powderBlue;
  static Color get peony => error;
}

/// Supporting tonal palette for clinical states, badges, and readable text.
class Pastel {
  static Color get lilac => C.lavender;
  static Color get rose => C.rose;
  static Color get mint => C.success;
  static Color get sky => C.magenta;
  static Color get butter => C.coral;
  static Color get cream => C.lavender;
  static Color get mist => C.mist;
  static Color get glow => C.aurora.withValues(alpha: 0.16);
}

/// Accent preset metadata (retained for preferences backward compatibility).
final accents = <String, (String, Color, Color)>{
  'lunera': ('Deep Twilight Lavender', C.brandLavender, C.powderBlue),
  'rose': ('Soft Rose & Lavender', C.rose, C.brandLavender),
  'lagoon': ('Powder Blue & Periwinkle', C.powderBlue, C.softPeriwinkle),
  'solstice': ('Warm Sand & Lavender', C.coral, C.brandLavender),
};

void applyAccent([String? id]) {
  // Unified Gentle Living / Gentle Night palette; kept as no-op for prefs compatibility.
}

/// Hormone series colors calibrated for readable charts in both Light and Dark modes.
Color hormoneColor(String hormoneId) {
  switch (hormoneId.toLowerCase()) {
    case 'progesterone':
    case 'p4':
      return C.coral;
    case 'testosterone':
    case 't':
      return C.magenta;
    case 'estradiol':
    case 'e2':
    default:
      return C.rose;
  }
}

/// Display heading helper using single-family Manrope SemiBold.
TextStyle display(double size, {Color? color, FontWeight? weight}) =>
    GoogleFonts.manrope(
      fontSize: size,
      fontWeight: weight ?? FontWeight.w600,
      height: 1.18,
      letterSpacing: -size * 0.015,
      color: color,
    );

/// Brand wordmark style in Manrope Bold.
TextStyle wordmark(double size, {Color? color, FontWeight? weight}) =>
    GoogleFonts.manrope(
      fontSize: size,
      fontWeight: weight ?? FontWeight.w700,
      letterSpacing: size * 0.02,
      height: 1.08,
      color: color,
    );

/// 4pt spacing scale for consistent vertical & horizontal rhythm.
class S {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

/// Concentric radius scale (design-system.md: 10, 16, 22, 28, pill).
class R {
  static const double chip = 10;
  static const double inner = 16;
  static const double card = 22;
  static const double modal = 28;
  static const double pill = 999;
}

/// Applies tabular numerals for aligned countdowns, doses, lab values, and stats.
TextStyle tabular(TextStyle base) =>
    base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

ThemeData? _cachedDarkTheme;

ThemeData buildTheme([Brightness b = Brightness.dark]) =>
    _cachedDarkTheme ??= _createDarkTheme();

ThemeData _createDarkTheme() {
  const tokens = LuneraColors.dark;
  final fg = tokens.textPrimary;

  final scheme = ColorScheme.fromSeed(
    seedColor: tokens.brandLavender,
    brightness: Brightness.dark,
  ).copyWith(
    primary: tokens.brandLavender,
    onPrimary: C.obsidianInk,
    secondary: tokens.secondary,
    onSecondary: C.obsidianInk,
    tertiary: tokens.warning,
    onTertiary: C.obsidianInk,
    surface: tokens.surface,
    surfaceContainerLowest: tokens.sectionBackground,
    surfaceContainerLow: tokens.background,
    surfaceContainer: tokens.surface,
    surfaceContainerHigh: tokens.elevatedSurface,
    surfaceContainerHighest: const Color(0xFF2D284A),
    onSurface: fg,
    onSurfaceVariant: tokens.textSecondary,
    outline: tokens.border,
    outlineVariant: tokens.border.withValues(alpha: 0.72),
    error: tokens.error,
    onError: C.obsidianInk,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    extensions: const [tokens],
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(
          fallbackColor: Colors.transparent,
        ),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: ZoomPageTransitionsBuilder(
          backgroundColor: Colors.transparent,
        ),
        TargetPlatform.linux: ZoomPageTransitionsBuilder(
          backgroundColor: Colors.transparent,
        ),
        TargetPlatform.fuchsia: ZoomPageTransitionsBuilder(
          backgroundColor: Colors.transparent,
        ),
      },
    ),
  );

  return base.copyWith(
    hoverColor: tokens.brandLavender.withValues(alpha: 0.06),
    focusColor: tokens.brandLavender.withValues(alpha: 0.14),
    highlightColor: tokens.brandLavender.withValues(alpha: 0.09),
    dividerColor: tokens.border,
    dividerTheme: DividerThemeData(
      color: tokens.border,
      thickness: 1,
    ),
    textTheme: GoogleFonts.manropeTextTheme(base.textTheme)
        .apply(bodyColor: fg, displayColor: fg),
    iconTheme: IconThemeData(color: tokens.textSecondary, size: 22),
    primaryIconTheme: IconThemeData(color: tokens.brandLavender, size: 22),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        tapTargetSize: MaterialTapTargetSize.padded,
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return tokens.brandLavender.withValues(alpha: 0.16);
          }
          if (states.contains(WidgetState.hovered)) {
            return tokens.brandLavender.withValues(alpha: 0.07);
          }
          return null;
        }),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.border;
          }
          return C.cloudWhite;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.textSecondary;
          }
          return C.obsidianInk;
        }),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.inner)),
        ),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: tokens.brandLavender, width: 1.5);
          }
          return null;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(tokens.textPrimary),
        side: WidgetStatePropertyAll(BorderSide(color: tokens.border)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.inner)),
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return tokens.brandLavender.withValues(alpha: 0.12);
          }
          if (states.contains(WidgetState.hovered)) {
            return tokens.brandLavender.withValues(alpha: 0.06);
          }
          return null;
        }),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(tokens.brandLavender),
        tapTargetSize: MaterialTapTargetSize.padded,
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return tokens.brandLavender.withValues(alpha: 0.12);
          }
          if (states.contains(WidgetState.hovered)) {
            return tokens.brandLavender.withValues(alpha: 0.06);
          }
          return null;
        }),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.dragged)) {
          return tokens.brandLavender.withValues(alpha: 0.45);
        }
        return tokens.brandLavender.withValues(alpha: 0.22);
      }),
      radius: const Radius.circular(999),
      thickness: const WidgetStatePropertyAll(6),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: fg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: IconThemeData(color: fg),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.surface,
      labelStyle: TextStyle(color: tokens.textSecondary),
      hintStyle: TextStyle(color: tokens.textSecondary.withValues(alpha: 0.80)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.inner),
        borderSide: BorderSide(color: tokens.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.inner),
        borderSide: BorderSide(color: tokens.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.inner),
        borderSide: BorderSide(color: tokens.brandLavender, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(R.modal),
        side: BorderSide(color: tokens.border, width: 1.0),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(R.modal)),
        side: BorderSide(color: tokens.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: tokens.elevatedSurface,
      contentTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

/// Global Obsidian Graphite canvas frozen inside a single static
/// [RepaintBoundary] for smooth 60/120fps scrolling with zero per-frame
/// [BackdropFilter] passes.
Widget appBackdrop(BuildContext context, Widget? child) {
  return DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF100E1B), Color(0xFF141223), Color(0xFF171429)],
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: _ObsidianBackdropCanvas(),
              ),
            ),
          ),
        ),
        if (child != null) child,
      ],
    ),
  );
}

/// Quiet deep-twilight backdrop with logo-inspired lavender, sky-blue, and rose
/// ambient planes plus an ultra-subtle non-interactive grain texture behind all
/// foreground content.
class _ObsidianBackdropCanvas extends StatelessWidget {
  const _ObsidianBackdropCanvas();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.85, -0.90),
              radius: 1.12,
              colors: [
                const Color(0xFF9474F4).withValues(alpha: 0.20),
                Colors.transparent,
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.95, 0.85),
              radius: 1.08,
              colors: [
                const Color(0xFF80C2FF).withValues(alpha: 0.12),
                Colors.transparent,
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.75, -0.25),
              radius: 0.92,
              colors: [
                const Color(0xFFE594B8).withValues(alpha: 0.08),
                Colors.transparent,
              ],
            ),
          ),
        ),
        const Positioned.fill(
          child: CustomPaint(
            painter: _SubtleGrainPainter(),
          ),
        ),
      ],
    );
  }
}

/// Deterministic, low-opacity background film grain frozen inside the root
/// [RepaintBoundary] so it adds tactile depth without covering text or blocking
/// pointer input.
class _SubtleGrainPainter extends CustomPainter {
  const _SubtleGrainPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rng = math.Random(42);
    final count =
        ((size.width * size.height) / 380).round().clamp(450, 1800);
    final lightPts = <Offset>[];
    final darkPts = <Offset>[];
    for (var i = 0; i < count; i++) {
      final pt = Offset(
        rng.nextDouble() * size.width,
        rng.nextDouble() * size.height,
      );
      if (i.isEven) {
        lightPts.add(pt);
      } else {
        darkPts.add(pt);
      }
    }
    final lightPaint = Paint()
      ..color = const Color(0xFFF4F2FC).withValues(alpha: 0.032)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.square;
    final darkPaint = Paint()
      ..color = const Color(0xFF07060D).withValues(alpha: 0.048)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.square;
    canvas.drawPoints(PointMode.points, lightPts, lightPaint);
    canvas.drawPoints(PointMode.points, darkPts, darkPaint);
  }

  @override
  bool shouldRepaint(covariant _SubtleGrainPainter oldDelegate) => false;
}

/// Selective frosted AppBar adapting cleanly between Gentle Living (Light)
/// and Gentle Night (Dark) with a crisp 1px hairline divider.
PreferredSizeWidget glassAppBar(
  BuildContext context, {
  required Widget title,
  List<Widget>? actions,
  Widget? leading,
  PreferredSizeWidget? bottom,
  bool centerTitle = false,
}) {
  final tokens = context.lunera;
  final fg = tokens.textPrimary;

  return AppBar(
    title: title,
    leading: leading,
    actions: actions,
    centerTitle: centerTitle,
    backgroundColor: Colors.transparent,
    foregroundColor: fg,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    iconTheme: IconThemeData(color: fg),
    actionsIconTheme: IconThemeData(color: fg),
    flexibleSpace: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tokens.glassChrome,
            tokens.background.withValues(alpha: tokens.isDark ? 0.88 : 0.90),
          ],
        ),
      ),
    ),
    bottom: bottom ??
        PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: tokens.border.withValues(alpha: tokens.isDark ? 0.65 : 0.85),
          ),
        ),
  );
}

/// Subtle diagonal specular rim stroke adapting cleanly to Light and Dark modes.
class GlassRimBorderPainter extends CustomPainter {
  const GlassRimBorderPainter({
    required this.radius,
    this.featured = false,
    this.strokeWidth = 1.0,
    this.accentColor,
    this.brightness,
  });

  final double radius;
  final bool featured;
  final double strokeWidth;
  final Color? accentColor;
  final Brightness? brightness;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(math.max(0, radius - strokeWidth / 2)),
    );

    final isDark = (brightness ?? (C.isDark ? Brightness.dark : Brightness.light)) ==
        Brightness.dark;
    final accent = accentColor ?? (isDark ? LuneraColors.dark.brandLavender : C.brandLavender);

    final topColor = isDark
        ? Colors.white.withValues(alpha: featured ? 0.28 : 0.16)
        : Colors.white.withValues(alpha: featured ? 0.96 : 0.84);
    final midColor = isDark
        ? accent.withValues(alpha: featured ? 0.26 : 0.12)
        : accent.withValues(alpha: featured ? 0.36 : 0.22);
    final bottomColor = isDark
        ? Colors.white.withValues(alpha: featured ? 0.14 : 0.08)
        : LuneraColors.light.border.withValues(alpha: featured ? 0.92 : 0.78);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.45, 1.0],
        colors: [topColor, midColor, bottomColor],
      ).createShader(rect);

    canvas.drawRRect(rrect, paint);

    // Subtle secondary inner refraction rim for featured/chrome glass surfaces
    // (pure vector stroke, zero blur overhead on GPU).
    if (featured) {
      final innerRect = rect.deflate(strokeWidth + 0.8);
      final innerRRect = RRect.fromRectAndRadius(
        innerRect,
        Radius.circular(math.max(0, radius - strokeWidth - 0.8)),
      );
      final innerPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.35, 1.0],
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.14 : 0.70),
            Colors.white.withValues(alpha: 0.0),
            accent.withValues(alpha: isDark ? 0.10 : 0.12),
          ],
        ).createShader(innerRect);
      canvas.drawRRect(innerRRect, innerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant GlassRimBorderPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.featured != featured ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.brightness != brightness;
}

/// Scroll-safe tactile press wrapper for interactive glass and solid surfaces.
/// Honors [MediaQuery.disableAnimationsOf] and cancels cleanly on drag gestures.
class TactilePressSurface extends StatefulWidget {
  const TactilePressSurface({
    super.key,
    required this.child,
    this.pressedScale = 0.975,
  });

  final Widget child;
  final double pressedScale;

  @override
  State<TactilePressSurface> createState() => _TactilePressSurfaceState();
}

class _TactilePressSurfaceState extends State<TactilePressSurface> {
  bool _pressed = false;
  Offset? _downPosition;

  void _setPressed(bool value) {
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) return widget.child;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _downPosition = e.position;
        _setPressed(true);
      },
      onPointerMove: (e) {
        final start = _downPosition;
        if (start != null && (e.position - start).distance > 12) {
          _downPosition = null;
          _setPressed(false);
        }
      },
      onPointerUp: (_) {
        _downPosition = null;
        _setPressed(false);
      },
      onPointerCancel: (_) {
        _downPosition = null;
        _setPressed(false);
      },
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: Duration(milliseconds: _pressed ? 80 : 180),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Lightweight one-shot GPU-composited entrance reveal (opacity + subtle slide).
/// Zero timers, zero persistent controllers; honors [MediaQuery.disableAnimationsOf].
class CalmReveal extends StatelessWidget {
  const CalmReveal({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.offsetY = 8,
  });

  final Widget child;
  final int delayMs;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (reduceMotion || isTestEnv) return child;

    const coreMs = 240;
    final totalMs = coreMs + delayMs;
    final startFrac = totalMs == 0 ? 0.0 : (delayMs / totalMs).clamp(0.0, 0.65);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(startFrac, 1.0, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, value, builtChild) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1.0 - value) * offsetY),
          child: builtChild,
        ),
      ),
    );
  }
}

/// Gentle Living / Gentle Night card decoration for container-based callers.
BoxDecoration cardBox(
  BuildContext c, {
  double radius = R.card,
  bool highlight = false,
  bool solid = false,
}) {
  final tokens = c.lunera;
  final isDark = tokens.isDark;
  return BoxDecoration(
    color: solid ? tokens.surface : null,
    gradient: solid
        ? null
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: highlight
                ? [tokens.glassFeaturedTop, tokens.glassFeaturedBottom]
                : [tokens.glassTop, tokens.glassBottom],
          ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: highlight
          ? tokens.brandLavender.withValues(alpha: isDark ? 0.45 : 0.65)
          : tokens.border.withValues(alpha: isDark ? 0.65 : 0.90),
      width: highlight ? 1.2 : 1.0,
    ),
    boxShadow: solid && !highlight && isDark
        ? null
        : [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: highlight ? 0.22 : 0.14)
                  : const Color(0xFF4A4468).withValues(alpha: highlight ? 0.08 : 0.05),
              blurRadius: highlight ? 16 : 10,
              offset: Offset(0, highlight ? 4 : 3),
            ),
          ],
  );
}

Widget pillButton(String label, VoidCallback onTap,
    {IconData? icon, Color? color}) {
  final bg = color ?? C.cloudWhite;
  final fg = bg.computeLuminance() > 0.30 ? C.obsidianInk : Colors.white;
  final style = FilledButton.styleFrom(
    backgroundColor: bg,
    foregroundColor: fg,
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
    textStyle: const TextStyle(fontWeight: FontWeight.w700),
  );
  return icon == null
      ? FilledButton(onPressed: onTap, style: style, child: Text(label))
      : FilledButton.icon(
          onPressed: onTap,
          style: style,
          icon: Icon(icon, size: 20),
          label: Text(label),
        );
}

/// Pill-shaped tab selector styled for Obsidian Smoked Glass (crisp off-white active pill).
class PillTabs<T> extends StatelessWidget {
  const PillTabs(
      {super.key,
      required this.items,
      required this.value,
      required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.sectionBackground.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: tokens.glassHighlight.withValues(alpha: 0.45),
          width: 0.9,
        ),
      ),
      child: Row(children: [
        for (final it in items)
          Expanded(
            child: Semantics(
              button: true,
              selected: it.$1 == value,
              label: it.$2,
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  hoverColor: tokens.brandLavender.withValues(alpha: 0.07),
                  focusColor: tokens.brandLavender.withValues(alpha: 0.14),
                  onTap: () => onChanged(it.$1),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: AnimatedContainer(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: it.$1 == value ? C.cloudWhite : null,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            it.$2,
                            maxLines: 1,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: it.$1 == value
                                  ? C.obsidianInk
                                  : tokens.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Lunera Gentle Living organic brand mark (keeps `MoonLogo` symbol for callers).
class MoonLogo extends StatelessWidget {
  const MoonLogo({super.key, this.size = 72});
  final double size;
  @override
  Widget build(BuildContext context) {
    final cachePx =
        (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(48, 512);
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: Image.asset(
          'assets/images/lunera_mark.png',
          cacheWidth: cachePx,
          cacheHeight: cachePx,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => CustomPaint(painter: _OrganicMarkPainter()),
        ),
      ),
    );
  }
}

class MoonLogoSmall extends StatelessWidget {
  const MoonLogoSmall({super.key});
  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: const MoonLogo(size: 28),
    );
  }
}

/// Primary horizontal Lunera Obsidian Smoked Glass wordmark lockup.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 44});
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return SizedBox(
      height: height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MoonLogo(size: height * 0.86),
          SizedBox(width: height * 0.24),
          Image.asset(
            'assets/images/lunera_wordmark.png',
            height: height * 0.56,
            fit: BoxFit.contain,
            color: tokens.textPrimary,
            colorBlendMode: BlendMode.srcIn,
            semanticLabel: appName,
            errorBuilder: (_, __, ___) => Text(
              appName,
              style: wordmark(height * 0.62, color: tokens.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrganicMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final topPetal = Path()
      ..moveTo(w * 0.42, h * 0.48)
      ..quadraticBezierTo(w * 0.40, h * 0.22, w * 0.64, h * 0.22)
      ..quadraticBezierTo(w * 0.68, h * 0.44, w * 0.42, h * 0.48)
      ..close();
    final baseWave = Path()
      ..moveTo(w * 0.20, h * 0.78)
      ..quadraticBezierTo(w * 0.28, h * 0.48, w * 0.80, h * 0.50)
      ..quadraticBezierTo(w * 0.74, h * 0.74, w * 0.44, h * 0.70)
      ..quadraticBezierTo(w * 0.28, h * 0.70, w * 0.20, h * 0.78)
      ..close();

    canvas.drawPath(
      topPetal,
      Paint()..color = C.brandLavender,
    );
    canvas.drawPath(
      baseWave,
      Paint()
        ..shader = const LinearGradient(
          colors: [C.brandLavender, C.powderBlue],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_OrganicMarkPainter o) => false;
}

/// Minimal geometric mark fallback icon (retained symbol for callers).
class CompassStarPainter extends CustomPainter {
  const CompassStarPainter({required this.color, this.glow = false});
  final Color color;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.42;

    if (glow) {
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawCircle(Offset(cx, cy), r * 0.9, glowPaint);
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, size.width * 0.08);
    canvas.drawCircle(Offset(cx, cy), r * 0.72, paint);
    canvas.drawCircle(Offset(cx, cy), r * 0.26, Paint()..color = color);
  }

  @override
  bool shouldRepaint(CompassStarPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.glow != glow;
}

/// Calm Deep Twilight Lavender backdrop for auth and lock screens.
class AuthScene extends StatelessWidget {
  const AuthScene({super.key, required this.child, this.darken = false});

  final Widget child;
  final bool darken;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                darken ? C.voidBg : C.midnight,
                C.midnight,
                C.surface,
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Soft Gentle Night / Gentle Living gradient helper (retained symbol).
class NightScene extends StatelessWidget {
  const NightScene({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => AuthScene(child: child);
}

/// Adaptive modal container: bottom sheet on compact windows (< 600dp),
/// centered dialog on tablets/desktop.
Future<T?> showSheet<T>(BuildContext c, Widget w) {
  final isWide = MediaQuery.sizeOf(c).width >= 600;
  if (!isWide) {
    return showModalBottomSheet<T>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (b) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              20, 0, 20, MediaQuery.of(b).viewInsets.bottom + 24),
          child: SingleChildScrollView(child: w),
        ),
      ),
    );
  }
  return showDialog<T>(
    context: c,
    builder: (b) {
      final tokens = b.lunera;
      final maxH = MediaQuery.sizeOf(b).height * 0.88;
      final borderRadius = BorderRadius.circular(R.modal);
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: maxH),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tokens.glassFeaturedTop,
                  tokens.glassFeaturedBottom,
                ],
              ),
              border: Border.all(
                color: tokens.glassHighlight.withValues(alpha: 0.45),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: tokens.isDark
                      ? Colors.black.withValues(alpha: 0.42)
                      : const Color(0xFF4A4468).withValues(alpha: 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
                          child: IconButton(
                            onPressed: () => Navigator.of(b).pop(),
                            icon: const Icon(LucideIcons.x, size: 20),
                            tooltip: b.tr('Close'),
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                        ),
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                          child: w,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Selective Glassmorphism / Solid surface card for Gentle Living & Gentle Night.
/// Set [solid] to `true` for forms, medication details, and long-form reading.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.highlight = false,
    this.solid = false,
    this.radius = R.card,
    this.accentColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlight;
  final bool solid;
  final double radius;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final isDark = tokens.isDark;
    final borderRadius = BorderRadius.circular(radius);
    final rimAccent = accentColor ?? tokens.brandLavender;

    final cardSurface = CustomPaint(
      foregroundPainter: solid
          ? null
          : GlassRimBorderPainter(
              radius: radius,
              featured: highlight,
              strokeWidth: highlight ? 1.15 : 0.95,
              accentColor: rimAccent,
              brightness: tokens.brightness,
            ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          color: solid ? tokens.surface : null,
          border: solid
              ? Border.all(
                  color: highlight
                      ? rimAccent.withValues(alpha: 0.55)
                      : tokens.border,
                )
              : null,
          gradient: solid
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: highlight
                      ? [
                          tokens.glassFeaturedTop,
                          tokens.glassFeaturedBottom
                        ]
                      : [tokens.glassTop, tokens.glassBottom],
                ),
        ),
        child: Material(
          color: Colors.transparent,
          child: Stack(
            children: [
              if (!solid)
                Positioned(
                  top: 0,
                  left: 20,
                  right: 20,
                  height: 1,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            tokens.glassHighlight.withValues(alpha: 0.0),
                            tokens.glassHighlight,
                            tokens.glassHighlight.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (onTap != null)
                InkWell(
                  onTap: onTap,
                  borderRadius: borderRadius,
                  hoverColor: tokens.primary.withValues(alpha: 0.05),
                  focusColor: tokens.primary.withValues(alpha: 0.12),
                  child: Padding(padding: padding, child: child),
                )
              else
                Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );

    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: highlight ? 0.28 : 0.18)
                : const Color(0xFF4A4468).withValues(alpha: highlight ? 0.08 : 0.05),
            blurRadius: highlight ? 18 : 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: cardSurface,
      ),
    );

    if (onTap == null) return card;
    return TactilePressSurface(child: card);
  }
}

/// Spotlight selective-glass card for primary focal points such as [DoseCard],
/// hormone summary charts, and calm companion highlights.
class GlassHeroCard extends StatelessWidget {
  const GlassHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.radius = R.modal,
    this.accentColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final isDark = tokens.isDark;
    final borderRadius = BorderRadius.circular(radius);
    final accent = accentColor ?? tokens.brandLavender;

    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.34)
                : const Color(0xFF4A4468).withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.16)
                : const Color(0xFF4A4468).withValues(alpha: 0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: CustomPaint(
          foregroundPainter: GlassRimBorderPainter(
            radius: radius,
            featured: true,
            strokeWidth: 1.1,
            accentColor: accent,
            brightness: tokens.brightness,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        tokens.glassFeaturedTop,
                        tokens.glassFeaturedBottom,
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.88),
                        tokens.sectionBackground.withValues(alpha: 0.82),
                      ],
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(0.88, -0.78),
                              radius: 1.15,
                              colors: [
                                accent.withValues(alpha: isDark ? 0.14 : 0.16),
                                accent.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 24,
                    right: 24,
                    height: 1.1,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              tokens.glassHighlight.withValues(alpha: 0.0),
                              tokens.glassHighlight,
                              tokens.glassHighlight.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onTap != null)
                    InkWell(
                      onTap: onTap,
                      borderRadius: borderRadius,
                      hoverColor: tokens.primary.withValues(alpha: 0.05),
                      focusColor: tokens.primary.withValues(alpha: 0.12),
                      child: Padding(padding: padding, child: child),
                    )
                  else
                    Padding(padding: padding, child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (onTap == null) return card;
    return TactilePressSurface(child: card);
  }
}

/// Consistent section header across settings and feature pages.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                    letterSpacing: 0.15,
                  ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      actionLabel!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.brandLavender,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rounded square thematic icon badge.
Widget iconBadge(
  IconData icon,
  Color color, {
  double size = 42,
  double iconSize = 22,
}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.24), width: 1.0),
    ),
    child: Icon(icon, color: color, size: iconSize),
  );
}

Widget gap(double h) => SizedBox(height: h);

Future<bool> confirm(BuildContext c, String text,
        {String ok = 'Delete'}) async =>
    (await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(c.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(d, true), child: Text(c.tr(ok))),
        ],
      ),
    )) ??
    false;

/// Calm organic backdrop helper (retained `LakeScene` symbol for compatibility).
class LakeScene extends StatelessWidget {
  const LakeScene({super.key, required this.child, this.moon = true});
  final Widget child;
  final bool moon;
  @override
  Widget build(BuildContext context) => AuthScene(child: child);
}
