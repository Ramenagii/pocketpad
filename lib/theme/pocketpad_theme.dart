import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Exact color tokens from the PocketPad Stitch UI/UX Redesign.
class PocketPadColors {
  static const primary = Color(0xFFFFC174);
  static const onPrimary = Color(0xFF472A00);
  static const primaryContainer = Color(0xFFF59E0B);
  static const onPrimaryContainer = Color(0xFF3B2200);

  static const secondary = Color(0xFF7BD0FF);
  static const onSecondary = Color(0xFF00354A);
  static const secondaryContainer = Color(0xFF00A6E0);
  static const onSecondaryContainer = Color(0xFF002433);

  static const connected = Color(0xFF34D399);
  static const onConnected = Color(0xFF003824);

  static const error = Color(0xFFFFB4AB);
  static const onError = Color(0xFF690005);
  static const errorContainer = Color(0xFF93000A);
  static const onErrorContainer = Color(0xFFFFDAD6);

  static const surface = Color(0xFF141312);
  static const surfaceContainerLowest = Color(0xFF0F0E0D);
  static const surfaceContainerLow = Color(0xFF1D1B1A);
  static const surfaceContainer = Color(0xFF211F1E);
  static const surfaceContainerHigh = Color(0xFF2B2A28);
  static const surfaceContainerHighest = Color(0xFF363433);

  static const onSurface = Color(0xFFE6E1DF);
  static const onSurfaceVariant = Color(0xFFD8C3AD);
  static const outline = Color(0xFFA08E7A);
  static const outlineVariant = Color(0xFF534434);
}

ThemeData buildPocketPadTheme() {
  const colorScheme = ColorScheme.dark(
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
