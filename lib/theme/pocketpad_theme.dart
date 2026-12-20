import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import '../services/app_settings.dart';

/// Dynamic color tokens supporting both PocketPad (Warm Amber/Charcoal)
/// and Apple iOS (Pure Black + System Blue) styles.
class PocketPadColors {
  static bool _apple = false;
  static void setAppleStyle(bool apple) => _apple = apple;

  static Color get primary => _apple ? const Color(0xFF64D2FF) : const Color(0xFFFFC174);
  static Color get onPrimary => _apple ? const Color(0xFF002033) : const Color(0xFF472A00);
  static Color get primaryContainer => _apple ? const Color(0xFF0A84FF) : const Color(0xFFF59E0B);
  static Color get onPrimaryContainer => _apple ? const Color(0xFFFFFFFF) : const Color(0xFF3B2200);

  static Color get secondary => _apple ? const Color(0xFF5E5CE6) : const Color(0xFF7BD0FF);
  static Color get onSecondary => _apple ? const Color(0xFFFFFFFF) : const Color(0xFF00354A);
  static Color get secondaryContainer => _apple ? const Color(0xFF5E5CE6) : const Color(0xFF00A6E0);
  static Color get onSecondaryContainer => _apple ? const Color(0xFFFFFFFF) : const Color(0xFF002433);

  static Color get connected => _apple ? const Color(0xFF30D158) : const Color(0xFF34D399);
  static Color get onConnected => const Color(0xFF003824);

  static Color get error => _apple ? const Color(0xFFFF453A) : const Color(0xFFFFB4AB);
  static Color get onError => _apple ? const Color(0xFFFFFFFF) : const Color(0xFF690005);
  static Color get errorContainer => _apple ? const Color(0xFF5C1111) : const Color(0xFF93000A);
  static Color get onErrorContainer => const Color(0xFFFFDAD6);

  static Color get surface => _apple ? const Color(0xFF000000) : const Color(0xFF141312);
  static Color get surfaceContainerLowest => _apple ? const Color(0xFF0A0A0C) : const Color(0xFF0F0E0D);
  static Color get surfaceContainerLow => _apple ? const Color(0xFF1C1C1E) : const Color(0xFF1D1B1A);
  static Color get surfaceContainer => _apple ? const Color(0xFF242426) : const Color(0xFF211F1E);
  static Color get surfaceContainerHigh => _apple ? const Color(0xFF2C2C2E) : const Color(0xFF2B2A28);
  static Color get surfaceContainerHighest => _apple ? const Color(0xFF3A3A3C) : const Color(0xFF363433);

  static Color get onSurface => _apple ? const Color(0xFFF5F5F7) : const Color(0xFFE6E1DF);
  static Color get onSurfaceVariant => _apple ? const Color(0xFFAEAEB2) : const Color(0xFFD8C3AD);
  static Color get outline => _apple ? const Color(0xFF8E8E93) : const Color(0xFFA08E7A);
  static Color get outlineVariant => _apple ? const Color(0xFF38383A) : const Color(0xFF534434);
}

ThemeData buildPocketPadTheme({UiStyle style = UiStyle.pocketpad}) {
  PocketPadColors.setAppleStyle(style == UiStyle.apple);
  final colorScheme = ColorScheme.dark(
    primary: PocketPadColors.primary,
    onPrimary: PocketPadColors.onPrimary,
    primaryContainer: PocketPadColors.primaryContainer,
    onPrimaryContainer: PocketPadColors.onPrimaryContainer,
    secondary: PocketPadColors.secondary,
    onSecondary: PocketPadColors.onSecondary,
    secondaryContainer: PocketPadColors.secondaryContainer,
    onSecondaryContainer: PocketPadColors.onSecondaryContainer,
    error: PocketPadColors.error,
    onError: PocketPadColors.onError,
    errorContainer: PocketPadColors.errorContainer,
    onErrorContainer: PocketPadColors.onErrorContainer,
    surface: PocketPadColors.surface,
    onSurface: PocketPadColors.onSurface,
    onSurfaceVariant: PocketPadColors.onSurfaceVariant,
    outline: PocketPadColors.outline,
    outlineVariant: PocketPadColors.outlineVariant,
    surfaceContainerLowest: PocketPadColors.surfaceContainerLowest,
    surfaceContainerLow: PocketPadColors.surfaceContainerLow,
    surfaceContainer: PocketPadColors.surfaceContainer,
    surfaceContainerHigh: PocketPadColors.surfaceContainerHigh,
    surfaceContainerHighest: PocketPadColors.surfaceContainerHighest,
  );

  final interFamily = GoogleFonts.inter().fontFamily;
  final baseText = ThemeData.dark().textTheme.apply(
        fontFamily: interFamily,
        bodyColor: PocketPadColors.onSurface,
        displayColor: PocketPadColors.onSurface,
      );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    fontFamily: interFamily,
    textTheme: baseText.copyWith(
      titleLarge: baseText.titleLarge?.copyWith(letterSpacing: -0.4, fontWeight: FontWeight.w600),
      titleMedium: baseText.titleMedium?.copyWith(letterSpacing: -0.25, fontWeight: FontWeight.w600),
      bodyLarge: baseText.bodyLarge?.copyWith(letterSpacing: -0.15),
      bodyMedium: baseText.bodyMedium?.copyWith(letterSpacing: -0.1),
      labelLarge: baseText.labelLarge?.copyWith(letterSpacing: -0.1, fontWeight: FontWeight.w600),
    ),
    scaffoldBackgroundColor: PocketPadColors.surface,
    canvasColor: PocketPadColors.surface,
    sliderTheme: SliderThemeData(
      activeTrackColor: PocketPadColors.primaryContainer,
      inactiveTrackColor: PocketPadColors.surfaceContainerHighest,
      thumbColor: PocketPadColors.primaryContainer,
      overlayColor: PocketPadColors.primaryContainer.withValues(alpha: 0.2),
      trackHeight: 4,
    ),
  );
}
