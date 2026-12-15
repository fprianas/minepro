import 'package:material_ui/material_ui.dart';

/// Color palette inspired by the Mine Pro brand logo and dark header UI.
class MineProColors {
  static const Color canvasDark = Color(0xFF0B141A);
  static const Color surfaceDark = Color(0xFF111B21);
  static const Color cardDark = Color(0xFF1F2C34);
  static const Color cardElevated = Color(0xFF26353E);
  static const Color borderSubtle = Color(0xFF2A3942);

  static const Color brandGold = Color(0xFFF5A600);
  static const Color brandRed = Color(0xFFE51919);
  static const Color brandRedDark = Color(0xFFB51212);

  static const Color textPrimary = Color(0xFFE9EDEF);
  static const Color textSecondary = Color(0xFF8696A0);
  static const Color safetyGreen = Color(0xFF22C55E);
}

ThemeData buildMineProTheme() {
  const colorScheme = ColorScheme.dark(
    primary: MineProColors.brandGold,
    onPrimary: Color(0xFF111B21),
    secondary: MineProColors.brandRed,
    onSecondary: Colors.white,
    surface: MineProColors.surfaceDark,
    onSurface: MineProColors.textPrimary,
    surfaceContainerHighest: MineProColors.cardDark,
    outline: MineProColors.borderSubtle,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: MineProColors.canvasDark,
    appBarTheme: const AppBarTheme(
      backgroundColor: MineProColors.cardDark,
      foregroundColor: MineProColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: MineProColors.surfaceDark,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: MineProColors.borderSubtle, width: 1),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: MineProColors.cardDark,
      indicatorColor: MineProColors.brandGold.withValues(alpha: 0.2),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: selected
              ? MineProColors.brandGold
              : MineProColors.textSecondary,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected
              ? MineProColors.brandGold
              : MineProColors.textSecondary,
        );
      }),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MineProColors.cardDark,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MineProColors.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MineProColors.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MineProColors.brandGold, width: 1.5),
      ),
      labelStyle: const TextStyle(color: MineProColors.textSecondary),
      hintStyle: const TextStyle(color: MineProColors.textSecondary),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: MineProColors.brandGold,
        foregroundColor: const Color(0xFF111B21),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: MineProColors.brandGold,
      foregroundColor: Color(0xFF111B21),
    ),
    dividerTheme: const DividerThemeData(
      color: MineProColors.borderSubtle,
      thickness: 1,
    ),
  );
}
