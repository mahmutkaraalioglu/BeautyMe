import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider extends ChangeNotifier {
  static const _themeKey = 'cosmeticxai_theme_mode';

  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  Future<void> loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themeKey);
      if (saved == 'dark') {
        _themeMode = ThemeMode.dark;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, mode == ThemeMode.dark ? 'dark' : 'light');
    } catch (_) {}
  }
}

/// Dual Design System: Soft Powder Pink (Light) & Modern Midnight Navy (Dark).
class AppTheme {
  AppTheme._();

  // --- Light Mode: Core Blush & Powder Pink Palette ---
  static const Color canvasBlush = Color(0xFFFFF8FA);
  static const Color surfaceBlush = Color(0xFFFEF1F5);
  static const Color petalPink = Color(0xFFFADCE6);
  static const Color powderBorder = Color(0xFFF2CDD9);
  static const Color rosePrimary = Color(0xFFC85A7C);
  static const Color roseDeep = Color(0xFF8E3552);
  static const Color mauveText = Color(0xFF4A2532);
  static const Color mutedMauve = Color(0xFF7D5664);

  // --- Dark Mode: Velvet Midnight Navy Palette (Low-Glare, Soft Transitions) ---
  static const Color navyCanvas = Color(0xFF0D1526);
  static const Color navyCard = Color(0xFF141F36);
  static const Color navySurface = Color(0xFF1B2845);
  static const Color navyPill = Color(0xFF223357);
  static const Color navyBorder = Color(0xFF26385C);
  static const Color navyAccent = Color(0xFF7CA7F5);
  static const Color navyAccentBright = Color(0xFFB3CDFC);
  static const Color navyText = Color(0xFFE2E9F7);
  static const Color navyMuted = Color(0xFF8FA3C4);

  // --- Context-Aware Adaptive Helpers ---
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color canvasBg(BuildContext context) =>
      isDark(context) ? navyCanvas : canvasBlush;

  static Color cardBg(BuildContext context) =>
      isDark(context) ? navyCard : Colors.white;

  static Color subtleBg(BuildContext context) =>
      isDark(context) ? navySurface : surfaceBlush;

  static Color pillBg(BuildContext context) =>
      isDark(context) ? navyPill : petalPink;

  static Color borderColor(BuildContext context) =>
      isDark(context) ? navyBorder : powderBorder;

  static Color accentColor(BuildContext context) =>
      isDark(context) ? navyAccent : rosePrimary;

  static Color accentDeepColor(BuildContext context) =>
      isDark(context) ? navyAccentBright : roseDeep;

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? navyText : mauveText;

  static Color textMuted(BuildContext context) =>
      isDark(context) ? navyMuted : mutedMauve;

  static Color highlightCardBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF17294D) : const Color(0xFFFFF2F6);

  // --- Light Gradients (preserved for backwards compatibility) ---
  static const LinearGradient summaryCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFDEEF3),
      Color(0xFFF9D5E2),
      Color(0xFFF2B8CD),
    ],
  );

  static const LinearGradient appBarGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFFF6F9),
      Color(0xFFFCE4ED),
    ],
  );

  static const LinearGradient primaryButtonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0xFFDC6E90),
      Color(0xFFB8476B),
    ],
  );

  static const LinearGradient bentoHighlightGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFEEFF4),
      Color(0xFFFAD8E4),
    ],
  );

  // --- Dark Navy Gradients ---
  static const LinearGradient darkAppBarGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF0E1930),
      Color(0xFF162749),
    ],
  );

  static const LinearGradient darkSummaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF162647),
      Color(0xFF1C325E),
      Color(0xFF233E73),
    ],
  );

  static const LinearGradient darkButtonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0xFF4A86E8),
      Color(0xFF2E63C4),
    ],
  );

  static const LinearGradient darkBentoGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF152544),
      Color(0xFF1E335C),
    ],
  );

  static LinearGradient appBarGrad(BuildContext context) =>
      isDark(context) ? darkAppBarGradient : appBarGradient;

  static LinearGradient summaryGrad(BuildContext context) =>
      isDark(context) ? darkSummaryGradient : summaryCardGradient;

  static LinearGradient buttonGrad(BuildContext context) =>
      isDark(context) ? darkButtonGradient : primaryButtonGradient;

  static LinearGradient bentoGrad(BuildContext context) =>
      isDark(context) ? darkBentoGradient : bentoHighlightGradient;

  static LinearGradient heroGrad(BuildContext context) => isDark(context)
      ? const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF172A52),
            Color(0xFF101E3A),
            navyCanvas,
          ],
          stops: [0.0, 0.62, 1.0],
        )
      : const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFCE2EC),
            Color(0xFFFAD3E2),
            canvasBlush,
          ],
          stops: [0.0, 0.65, 1.0],
        );

  static List<BoxShadow> get softCardShadow => [
        BoxShadow(
          color: rosePrimary.withValues(alpha: 0.06),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ];

  static List<BoxShadow> cardShadow(BuildContext context) => isDark(context)
      ? [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ]
      : softCardShadow;

  static ThemeData get lightTheme {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: rosePrimary,
      brightness: Brightness.light,
      primary: rosePrimary,
      onPrimary: Colors.white,
      primaryContainer: petalPink,
      onPrimaryContainer: roseDeep,
      secondary: const Color(0xFFB5657E),
      secondaryContainer: const Color(0xFFFCE8EF),
      onSecondaryContainer: roseDeep,
      surface: Colors.white,
      onSurface: mauveText,
      onSurfaceVariant: mutedMauve,
      outline: const Color(0xFFD9A7B8),
      outlineVariant: powderBorder,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: canvasBlush,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFFCE8EF),
        foregroundColor: mauveText,
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: mauveText,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: powderBorder, width: 1.1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFFFFBFC),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(
          color: mutedMauve.withValues(alpha: 0.72),
          fontSize: 13.5,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: powderBorder, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: rosePrimary, width: 1.8),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: powderBorder),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: rosePrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: roseDeep,
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFE7B8C8), width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceBlush,
        side: const BorderSide(color: powderBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        labelStyle: const TextStyle(
          color: mauveText,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return petalPink;
            }
            return Colors.white;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return roseDeep;
            }
            return mutedMauve;
          }),
          side: const WidgetStatePropertyAll(
            BorderSide(color: powderBorder, width: 1.1),
          ),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF4A86E8),
      brightness: Brightness.dark,
      primary: navyAccent,
      onPrimary: const Color(0xFF071226),
      primaryContainer: navyPill,
      onPrimaryContainer: navyAccentBright,
      secondary: const Color(0xFF7FA6E8),
      secondaryContainer: navySurface,
      onSecondaryContainer: navyText,
      surface: navyCard,
      onSurface: navyText,
      onSurfaceVariant: navyMuted,
      outline: const Color(0xFF3A568C),
      outlineVariant: navyBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: darkScheme,
      scaffoldBackgroundColor: navyCanvas,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF101D38),
        foregroundColor: navyText,
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: navyText,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: navyCard,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: navyBorder, width: 1.1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: navySurface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(
          color: navyMuted.withValues(alpha: 0.78),
          fontSize: 13.5,
        ),
        labelStyle: const TextStyle(color: navyMuted),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: navyBorder, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: navyAccent, width: 1.8),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: navyBorder),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF3D75D6),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: navyAccentBright,
          backgroundColor: navySurface,
          side: const BorderSide(color: navyBorder, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: navySurface,
        selectedColor: navyPill,
        side: const BorderSide(color: navyBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        labelStyle: const TextStyle(
          color: navyText,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return navyPill;
            }
            return navySurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return navyAccentBright;
            }
            return navyMuted;
          }),
          side: const WidgetStatePropertyAll(
            BorderSide(color: navyBorder, width: 1.1),
          ),
        ),
      ),
    );
  }
}
