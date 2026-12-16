import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Invariant brand accents and semantic colors shared across themes.
class MineProColors {
  static const Color brandGold = Color(0xFFFAB503);
  static const Color brandGoldDeep = Color(0xFFD97706);
  static const Color brandGoldSoft = Color(0xFFFFD15C);
  static const Color brandRed = Color(0xFFF8001A);
  static const Color brandRedDark = Color(0xFFCD0014);
  static const Color safetyGreen = Color(0xFF22C55E);
  static const Color readBlue = Color(0xFF0EA5E9);
}

/// Persists and broadcasts the active [ThemeMode] across the app.
class MineProThemeController extends ChangeNotifier {
  static const _prefKey = 'minepro_theme_mode';
  ThemeMode _mode = ThemeMode.light;

  ThemeMode get mode => _mode;
  bool get isDark => _mode == ThemeMode.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        _mode = ThemeMode.dark;
      } else if (saved == 'light') {
        _mode = ThemeMode.light;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setDark(bool dark) async {
    final next = dark ? ThemeMode.dark : ThemeMode.light;
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, dark ? 'dark' : 'light');
    } catch (_) {}
  }

  Future<void> toggle() => setDark(!isDark);
}

/// Theme-adaptive surface, text, gradient, and chat tokens for Mine Pro.
class MineProPalette extends ThemeExtension<MineProPalette> {
  final Brightness brightness;
  final Color canvas;
  final Color surface;
  final Color card;
  final Color cardElevated;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color accentText;
  final Color onAccent;
  final Color danger;
  final Color heroStart;
  final Color heroMid;
  final Color heroEnd;
  final Color heroText;
  final Color heroTextMuted;
  final Color softTileBg;
  final Color softTileIcon;
  final Color chatOutgoing;
  final Color chatOutgoingText;
  final Color chatOutgoingMeta;
  final Color chatIncoming;
  final Color chatWallpaperPattern;
  final Color cardShadow;
  final Color toastBgStart;
  final Color toastBgEnd;
  final Color toastBorder;

  const MineProPalette({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.card,
    required this.cardElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.accentText,
    required this.onAccent,
    required this.danger,
    required this.heroStart,
    required this.heroMid,
    required this.heroEnd,
    required this.heroText,
    required this.heroTextMuted,
    required this.softTileBg,
    required this.softTileIcon,
    required this.chatOutgoing,
    required this.chatOutgoingText,
    required this.chatOutgoingMeta,
    required this.chatIncoming,
    required this.chatWallpaperPattern,
    required this.cardShadow,
    required this.toastBgStart,
    required this.toastBgEnd,
    required this.toastBorder,
  });

  static const light = MineProPalette(
    brightness: Brightness.light,
    canvas: Color(0xFFF3F6FB),
    surface: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardElevated: Color(0xFFEEF2F8),
    border: Color(0xFFE2E8F0),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    accent: Color(0xFFF59E0B),
    accentText: Color(0xFFB45309),
    onAccent: Color(0xFF091116),
    danger: Color(0xFFDC2626),
    heroStart: Color(0xFF152548),
    heroMid: Color(0xFF233B73),
    heroEnd: Color(0xFFB45309),
    heroText: Color(0xFFFFFFFF),
    heroTextMuted: Color(0xFFDCE6FA),
    softTileBg: Color(0xFFEBF2FF),
    softTileIcon: Color(0xFF1D4ED8),
    chatOutgoing: Color(0xFFDCFCE7),
    chatOutgoingText: Color(0xFF0F172A),
    chatOutgoingMeta: Color(0xFF475569),
    chatIncoming: Color(0xFFFFFFFF),
    chatWallpaperPattern: Color(0x0D0F172A),
    cardShadow: Color(0x140F172A),
    toastBgStart: Color(0xFFFFFFFF),
    toastBgEnd: Color(0xFFF8FAFC),
    toastBorder: Color(0xFFF59E0B),
  );

  static const dark = MineProPalette(
    brightness: Brightness.dark,
    canvas: Color(0xFF091116),
    surface: Color(0xFF101A21),
    card: Color(0xFF18252E),
    cardElevated: Color(0xFF20303B),
    border: Color(0xFF263845),
    textPrimary: Color(0xFFEFF3F6),
    textSecondary: Color(0xFF8C9DA8),
    accent: Color(0xFFFAB503),
    accentText: Color(0xFFFFD15C),
    onAccent: Color(0xFF091116),
    danger: Color(0xFFF87171),
    heroStart: Color(0xFF0E1B2A),
    heroMid: Color(0xFF172B42),
    heroEnd: Color(0xFF5A3708),
    heroText: Color(0xFFFFFFFF),
    heroTextMuted: Color(0xFFCBD5E1),
    softTileBg: Color(0xFF1A2A36),
    softTileIcon: Color(0xFFFAB503),
    chatOutgoing: Color(0xFF005C4B),
    chatOutgoingText: Color(0xFFEFF3F6),
    chatOutgoingMeta: Color(0xB3FFFFFF),
    chatIncoming: Color(0xFF18252E),
    chatWallpaperPattern: Color(0x0AFFFFFF),
    cardShadow: Color(0x52000000),
    toastBgStart: Color(0xFF1F2F3B),
    toastBgEnd: Color(0xFF101A21),
    toastBorder: Color(0xB8FAB503),
  );

  bool get isDark => brightness == Brightness.dark;

  static MineProPalette of(BuildContext context) {
    final ext = Theme.of(context).extension<MineProPalette>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  MineProPalette copyWith({
    Brightness? brightness,
    Color? canvas,
    Color? surface,
    Color? card,
    Color? cardElevated,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? accentText,
    Color? onAccent,
    Color? danger,
    Color? heroStart,
    Color? heroMid,
    Color? heroEnd,
    Color? heroText,
    Color? heroTextMuted,
    Color? softTileBg,
    Color? softTileIcon,
    Color? chatOutgoing,
    Color? chatOutgoingText,
    Color? chatOutgoingMeta,
    Color? chatIncoming,
    Color? chatWallpaperPattern,
    Color? cardShadow,
    Color? toastBgStart,
    Color? toastBgEnd,
    Color? toastBorder,
  }) {
    return MineProPalette(
      brightness: brightness ?? this.brightness,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      cardElevated: cardElevated ?? this.cardElevated,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      onAccent: onAccent ?? this.onAccent,
      danger: danger ?? this.danger,
      heroStart: heroStart ?? this.heroStart,
      heroMid: heroMid ?? this.heroMid,
      heroEnd: heroEnd ?? this.heroEnd,
      heroText: heroText ?? this.heroText,
      heroTextMuted: heroTextMuted ?? this.heroTextMuted,
      softTileBg: softTileBg ?? this.softTileBg,
      softTileIcon: softTileIcon ?? this.softTileIcon,
      chatOutgoing: chatOutgoing ?? this.chatOutgoing,
      chatOutgoingText: chatOutgoingText ?? this.chatOutgoingText,
      chatOutgoingMeta: chatOutgoingMeta ?? this.chatOutgoingMeta,
      chatIncoming: chatIncoming ?? this.chatIncoming,
      chatWallpaperPattern: chatWallpaperPattern ?? this.chatWallpaperPattern,
      cardShadow: cardShadow ?? this.cardShadow,
      toastBgStart: toastBgStart ?? this.toastBgStart,
      toastBgEnd: toastBgEnd ?? this.toastBgEnd,
      toastBorder: toastBorder ?? this.toastBorder,
    );
  }

  @override
  MineProPalette lerp(ThemeExtension<MineProPalette>? other, double t) {
    if (other is! MineProPalette) return this;
    return MineProPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardElevated: Color.lerp(cardElevated, other.cardElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroMid: Color.lerp(heroMid, other.heroMid, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      heroText: Color.lerp(heroText, other.heroText, t)!,
      heroTextMuted: Color.lerp(heroTextMuted, other.heroTextMuted, t)!,
      softTileBg: Color.lerp(softTileBg, other.softTileBg, t)!,
      softTileIcon: Color.lerp(softTileIcon, other.softTileIcon, t)!,
      chatOutgoing: Color.lerp(chatOutgoing, other.chatOutgoing, t)!,
      chatOutgoingText:
          Color.lerp(chatOutgoingText, other.chatOutgoingText, t)!,
      chatOutgoingMeta:
          Color.lerp(chatOutgoingMeta, other.chatOutgoingMeta, t)!,
      chatIncoming: Color.lerp(chatIncoming, other.chatIncoming, t)!,
      chatWallpaperPattern:
          Color.lerp(chatWallpaperPattern, other.chatWallpaperPattern, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      toastBgStart: Color.lerp(toastBgStart, other.toastBgStart, t)!,
      toastBgEnd: Color.lerp(toastBgEnd, other.toastBgEnd, t)!,
      toastBorder: Color.lerp(toastBorder, other.toastBorder, t)!,
    );
  }
}

extension MineProThemeContext on BuildContext {
  MineProPalette get minePro => MineProPalette.of(this);
}

ThemeData buildMineProLightTheme() => _buildTheme(MineProPalette.light);
ThemeData buildMineProDarkTheme() => _buildTheme(MineProPalette.dark);

ThemeData _buildTheme(MineProPalette p) {
  final isDark = p.isDark;
  final colorScheme = ColorScheme(
    brightness: p.brightness,
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: MineProColors.brandRed,
    onSecondary: Colors.white,
    error: p.danger,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.textPrimary,
    surfaceContainerHighest: p.cardElevated,
    outline: p.border,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: p.canvas,
    extensions: [p],
    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: p.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: p.card,
      elevation: isDark ? 0 : 1.5,
      shadowColor: p.cardShadow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: p.border, width: isDark ? 1 : 0.9),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      height: 68,
      indicatorColor: p.accent.withValues(alpha: isDark ? 0.18 : 0.16),
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? p.accentText : p.textSecondary,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? p.accentText : p.textSecondary,
        );
      }),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.cardElevated,
      selectedColor: p.accent.withValues(alpha: isDark ? 0.22 : 0.18),
      side: BorderSide(color: p.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      labelStyle: TextStyle(
        color: p.textPrimary,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
      secondaryLabelStyle: TextStyle(
        color: p.accentText,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
      checkmarkColor: p.accentText,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? p.card : p.cardElevated,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.accent, width: 1.6),
      ),
      labelStyle: TextStyle(color: p.textSecondary, fontSize: 13.5),
      hintStyle: TextStyle(color: p.textSecondary, fontSize: 13.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.textPrimary,
        side: BorderSide(color: p.border),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accentText,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? p.cardElevated : const Color(0xFF1E293B),
      contentTextStyle: const TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.border),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1),
  );
}
