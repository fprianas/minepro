import 'package:material_ui/material_ui.dart';

/// Refined dark obsidian-slate & safety-amber palette matching the Mine Pro icon.
class MineProColors {
  static const Color canvasDark = Color(0xFF091116);
  static const Color surfaceDark = Color(0xFF101A21);
  static const Color cardDark = Color(0xFF18252E);
  static const Color cardElevated = Color(0xFF20303B);
  static const Color borderSubtle = Color(0xFF263845);

  static const Color brandGold = Color(0xFFFAB503);
  static const Color brandGoldSoft = Color(0xFFFFD15C);
  static const Color brandRed = Color(0xFFF8001A);
  static const Color brandRedDark = Color(0xFFCD0014);

  static const Color textPrimary = Color(0xFFEFF3F6);
  static const Color textSecondary = Color(0xFF8C9DA8);
  static const Color safetyGreen = Color(0xFF22C55E);
  static const Color chatOutgoing = Color(0xFF005C4B);
  static const Color readBlue = Color(0xFF53BDEB);
}

ThemeData buildMineProTheme() {
  const colorScheme = ColorScheme.dark(
    primary: MineProColors.brandGold,
    onPrimary: Color(0xFF091116),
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
      backgroundColor: MineProColors.surfaceDark,
      foregroundColor: MineProColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: MineProColors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: MineProColors.surfaceDark,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: MineProColors.borderSubtle, width: 1),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: MineProColors.surfaceDark,
      height: 68,
      indicatorColor: MineProColors.brandGold.withValues(alpha: 0.16),
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected
              ? MineProColors.brandGold
              : MineProColors.textSecondary,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected
              ? MineProColors.brandGold
              : MineProColors.textSecondary,
        );
      }),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: MineProColors.cardDark,
      selectedColor: MineProColors.brandGold.withValues(alpha: 0.2),
      side: const BorderSide(color: MineProColors.borderSubtle),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      labelStyle: const TextStyle(
        color: MineProColors.textPrimary,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
      secondaryLabelStyle: const TextStyle(
        color: MineProColors.brandGold,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
      checkmarkColor: MineProColors.brandGold,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MineProColors.cardDark,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: MineProColors.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: MineProColors.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: MineProColors.brandGold, width: 1.5),
      ),
      labelStyle: const TextStyle(color: MineProColors.textSecondary, fontSize: 13.5),
      hintStyle: const TextStyle(color: MineProColors.textSecondary, fontSize: 13.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: MineProColors.brandGold,
        foregroundColor: MineProColors.canvasDark,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: MineProColors.textPrimary,
        side: const BorderSide(color: MineProColors.borderSubtle),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: MineProColors.brandGold,
      foregroundColor: MineProColors.canvasDark,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: MineProColors.cardElevated,
      contentTextStyle: const TextStyle(color: MineProColors.textPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: MineProColors.borderSubtle),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: MineProColors.borderSubtle,
      thickness: 1,
    ),
  );
}
