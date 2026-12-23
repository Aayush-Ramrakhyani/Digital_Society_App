/*
 * theme.dart
 *
 * App-wide Light & Dark Material 3 theme system for Griha, powered by a
 * ThemeExtension (GrihaThemeColors) and a reactive ThemeController.
 * Separates brand accent (Marigold/Saffron) from semantic warning/info hues
 * and guarantees accessible contrast across light and dark surfaces.
 */

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds theme-mode preference and persists changes via SharedPreferences.
class ThemeController extends ValueNotifier<ThemeMode> {
  static const _prefKey = 'griha_theme_mode';

  ThemeController([super.initial = ThemeMode.light]);

  bool get isDark => value == ThemeMode.dark;

  Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        value = ThemeMode.dark;
      } else if (saved == 'light') {
        value = ThemeMode.light;
      }
    } catch (_) {}
  }

  void toggle() {
    value = isDark ? ThemeMode.light : ThemeMode.dark;
    _save(value);
  }

  Future<void> _save(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, mode == ThemeMode.dark ? 'dark' : 'light');
    } catch (_) {}
  }
}

/// Inherited notifier providing [ThemeController] down the widget tree.
class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ThemeScope>();
    assert(scope != null, 'ThemeScope not found in widget tree');
    return scope!.notifier!;
  }

  static ThemeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeScope>()?.notifier;
}

/// Custom semantic tokens that adapt seamlessly between Light and Dark mode.
@immutable
class GrihaThemeColors extends ThemeExtension<GrihaThemeColors> {
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceBorder;
  final Color cardShadow;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color primary;
  final Color primaryLight;
  final Color primaryDark;
  final Color accent;
  final Color accentSoft;
  final Color success;
  final Color successBg;
  final Color warning;
  final Color warningBg;
  final Color warningFg;
  final Color danger;
  final Color dangerBg;
  final Color info;
  final Color infoBg;
  final List<Color> headerColors;
  final List<Color> memberCardColors;
  final List<Color> committeeCardColors;
  final Color glassSurface;
  final Color glassBorder;

  const GrihaThemeColors({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceBorder,
    required this.cardShadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.primary,
    required this.primaryLight,
    required this.primaryDark,
    required this.accent,
    required this.accentSoft,
    required this.success,
    required this.successBg,
    required this.warning,
    required this.warningBg,
    required this.warningFg,
    required this.danger,
    required this.dangerBg,
    required this.info,
    required this.infoBg,
    required this.headerColors,
    required this.memberCardColors,
    required this.committeeCardColors,
    required this.glassSurface,
    required this.glassBorder,
  });

  static const light = GrihaThemeColors(
    background: Color(0xFFF8F6F0),
    surface: Colors.white,
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceBorder: Color(0xFFE5E0D5),
    cardShadow: Color(0x141B4332),
    textPrimary: Color(0xFF1C1917),
    textSecondary: Color(0xFF6B655B),
    divider: Color(0xFFE7E2D8),
    primary: Color(0xFF1B4332),
    primaryLight: Color(0xFF2D6A4F),
    primaryDark: Color(0xFF0D281D),
    accent: Color(0xFFE07A2B),
    accentSoft: Color(0xFFFFEDD5),
    success: Color(0xFF15803D),
    successBg: Color(0xFFDCFCE7),
    warning: Color(0xFFD97706),
    warningBg: Color(0xFFFEF3C7),
    warningFg: Color(0xFF92400E),
    danger: Color(0xFFB91C1C),
    dangerBg: Color(0xFFFEE2E2),
    info: Color(0xFF9D174D),
    infoBg: Color(0xFFFCE7F3),
    headerColors: [Color(0xFF0D281D), Color(0xFF1B4332), Color(0xFF2D6A4F)],
    memberCardColors: [Color(0xFF133325), Color(0xFF23533D), Color(0xFF347456)],
    committeeCardColors: [Color(0xFF291711), Color(0xFF5C2B1B), Color(0xFF9A4627)],
    glassSurface: Color(0xEBFFFFFF),
    glassBorder: Color(0xCCE5E0D5),
  );

  static const dark = GrihaThemeColors(
    background: Color(0xFF0E1411),
    surface: Color(0xFF17201B),
    surfaceElevated: Color(0xFF212C26),
    surfaceBorder: Color(0xFF2F3E35),
    cardShadow: Color(0x55000000),
    textPrimary: Color(0xFFF5F3ED),
    textSecondary: Color(0xFFA6B1A8),
    divider: Color(0xFF2A3730),
    primary: Color(0xFF34D399),
    primaryLight: Color(0xFF6EE7B7),
    primaryDark: Color(0xFF0B1F16),
    accent: Color(0xFFFB923C),
    accentSoft: Color(0x33FB923C),
    success: Color(0xFF4ADE80),
    successBg: Color(0x244ADE80),
    warning: Color(0xFFFBBF24),
    warningBg: Color(0x24FBBF24),
    warningFg: Color(0xFFFDE68A),
    danger: Color(0xFFF87171),
    dangerBg: Color(0x24F87171),
    info: Color(0xFFF472B6),
    infoBg: Color(0x24F472B6),
    headerColors: [Color(0xFF0A1D15), Color(0xFF163829), Color(0xFF245740)],
    memberCardColors: [Color(0xFF0F291E), Color(0xFF1B4332), Color(0xFF2D6A4F)],
    committeeCardColors: [Color(0xFF23130E), Color(0xFF432116), Color(0xFF7C3820)],
    glassSurface: Color(0xD917201B),
    glassBorder: Color(0x2EFFFFFF),
  );

  BoxDecoration get headerDecoration => BoxDecoration(
        gradient: LinearGradient(
          colors: headerColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      );

  @override
  GrihaThemeColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceBorder,
    Color? cardShadow,
    Color? textPrimary,
    Color? textSecondary,
    Color? divider,
    Color? primary,
    Color? primaryLight,
    Color? primaryDark,
    Color? accent,
    Color? accentSoft,
    Color? success,
    Color? successBg,
    Color? warning,
    Color? warningBg,
    Color? warningFg,
    Color? danger,
    Color? dangerBg,
    Color? info,
    Color? infoBg,
    List<Color>? headerColors,
    List<Color>? memberCardColors,
    List<Color>? committeeCardColors,
    Color? glassSurface,
    Color? glassBorder,
  }) {
    return GrihaThemeColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceBorder: surfaceBorder ?? this.surfaceBorder,
      cardShadow: cardShadow ?? this.cardShadow,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      primary: primary ?? this.primary,
      primaryLight: primaryLight ?? this.primaryLight,
      primaryDark: primaryDark ?? this.primaryDark,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      success: success ?? this.success,
      successBg: successBg ?? this.successBg,
      warning: warning ?? this.warning,
      warningBg: warningBg ?? this.warningBg,
      warningFg: warningFg ?? this.warningFg,
      danger: danger ?? this.danger,
      dangerBg: dangerBg ?? this.dangerBg,
      info: info ?? this.info,
      infoBg: infoBg ?? this.infoBg,
      headerColors: headerColors ?? this.headerColors,
      memberCardColors: memberCardColors ?? this.memberCardColors,
      committeeCardColors: committeeCardColors ?? this.committeeCardColors,
      glassSurface: glassSurface ?? this.glassSurface,
      glassBorder: glassBorder ?? this.glassBorder,
    );
  }

  @override
  GrihaThemeColors lerp(ThemeExtension<GrihaThemeColors>? other, double t) {
    if (other is! GrihaThemeColors) return this;
    return GrihaThemeColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceBorder: Color.lerp(surfaceBorder, other.surfaceBorder, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryLight: Color.lerp(primaryLight, other.primaryLight, t)!,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      success: Color.lerp(success, other.success, t)!,
      successBg: Color.lerp(successBg, other.successBg, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      warningFg: Color.lerp(warningFg, other.warningFg, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerBg: Color.lerp(dangerBg, other.dangerBg, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoBg: Color.lerp(infoBg, other.infoBg, t)!,
      headerColors: [
        for (int i = 0; i < headerColors.length; i++)
          Color.lerp(headerColors[i], other.headerColors[i], t)!,
      ],
      memberCardColors: [
        for (int i = 0; i < memberCardColors.length; i++)
          Color.lerp(memberCardColors[i], other.memberCardColors[i], t)!,
      ],
      committeeCardColors: [
        for (int i = 0; i < committeeCardColors.length; i++)
          Color.lerp(committeeCardColors[i], other.committeeCardColors[i], t)!,
      ],
      glassSurface: Color.lerp(glassSurface, other.glassSurface, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
    );
  }
}

extension GrihaThemeX on BuildContext {
  GrihaThemeColors get griha =>
      Theme.of(this).extension<GrihaThemeColors>() ?? GrihaThemeColors.light;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

class AppTheme {
  // Legacy static tokens mapped to the refined light palette
  static const Color primary = Color(0xFF1B4332);
  static const Color primaryLight = Color(0xFF2D6A4F);
  static const Color primaryDark = Color(0xFF0D281D);
  static const Color accent = Color(0xFFE07A2B);
  static const Color accentLight = Color(0xFFFFEDD5);
  static const Color background = Color(0xFFF8F6F0);
  static const Color surface = Colors.white;
  static const Color success = Color(0xFF15803D);
  static const Color successLight = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFD97706);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color danger = Color(0xFFB91C1C);
  static const Color dangerLight = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF9D174D);
  static const Color infoLight = Color(0xFFFCE7F3);
  static const Color textPrimary = Color(0xFF1C1917);
  static const Color textSecondary = Color(0xFF6B655B);
  static const Color divider = Color(0xFFE7E2D8);

  /// Helper for KPI figures, currency amounts, dates, and house codes.
  static TextStyle tabular(TextStyle base) =>
      base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  static TextStyle display(
    BuildContext context, {
    double size = 22,
    FontWeight weight = FontWeight.w700,
    Color? color,
  }) =>
      GoogleFonts.outfit(
        fontSize: size,
        fontWeight: weight,
        color: color ?? context.griha.textPrimary,
      );

  static ThemeData get light => _buildTheme(
        brightness: Brightness.light,
        tokens: GrihaThemeColors.light,
      );

  static ThemeData get dark => _buildTheme(
        brightness: Brightness.dark,
        tokens: GrihaThemeColors.dark,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required GrihaThemeColors tokens,
  }) {
    final isDark = brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: tokens.primary,
        brightness: brightness,
        primary: tokens.primary,
        secondary: tokens.accent,
        surface: tokens.surface,
        error: tokens.danger,
      ),
    );

    final poppins = GoogleFonts.poppinsTextTheme(base.textTheme).apply(
      bodyColor: tokens.textPrimary,
      displayColor: tokens.textPrimary,
    );

    final textTheme = poppins.copyWith(
      displayLarge: GoogleFonts.outfit(
        textStyle: poppins.displayLarge,
        fontWeight: FontWeight.w700,
      ),
      headlineMedium: GoogleFonts.outfit(
        textStyle: poppins.headlineMedium,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: GoogleFonts.outfit(
        textStyle: poppins.titleLarge,
        fontWeight: FontWeight.w700,
      ),
    );

    return base.copyWith(
      scaffoldBackgroundColor: tokens.background,
      textTheme: textTheme,
      extensions: [tokens],
      dividerColor: tokens.divider,
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.outfit(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: isDark ? 0 : 2,
        shadowColor: tokens.cardShadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.surfaceBorder, width: 1),
        ),
        color: tokens.surface,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: GoogleFonts.outfit(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.surfaceBorder, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? tokens.surfaceElevated : Colors.white,
        hintStyle: TextStyle(color: tokens.textSecondary.withValues(alpha: 0.75)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.surfaceBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.surfaceBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.danger),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: TextStyle(color: tokens.textSecondary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        indicatorColor: tokens.primary.withValues(alpha: isDark ? 0.25 : 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? tokens.primary : tokens.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: tokens.primary);
          }
          return IconThemeData(color: tokens.textSecondary);
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? tokens.surfaceElevated : tokens.background,
        side: BorderSide(color: tokens.surfaceBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: tokens.surfaceBorder),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tokens.accent,
        foregroundColor: const Color(0xFF1C1917),
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

BoxDecoration get headerGradient => const BoxDecoration(
      gradient: LinearGradient(
        colors: [
          AppTheme.primaryDark,
          AppTheme.primary,
          AppTheme.primaryLight,
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    );
