import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens from the Stitch board "DS1 – Foundations".
/// Every screen must use these — no hard-coded colours or radii elsewhere.
class VColors {
  VColors._();

  static const primary = Color(0xFF3730A3); // Indigo, AA 9.5:1
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFFE0E7FF);

  static const accent = Color(0xFFF59E0B); // Saffron — fills/dots only, never text (2.1:1)
  static const accentText = Color(0xFFB45309);
  static const accentContainer = Color(0xFFFEF3C7);

  static const recording = Color(0xFFE11D48); // Reserved for live recording only
  static const recordingContainer = Color(0xFFFFE4E8);
  static const success = Color(0xFF15803D);
  static const error = Color(0xFFB42318);
  static const info = Color(0xFF0369A1);
  static const infoContainer = Color(0xFFE0F2FE);

  // Neutral 10-step scale
  static const n0 = Color(0xFFFFFFFF);
  static const n1 = Color(0xFFF7F7FB); // app background
  static const n2 = Color(0xFFEEEEF4);
  static const n3 = Color(0xFFDEDEE8); // borders
  static const n4 = Color(0xFFC4C4D2);
  static const n5 = Color(0xFF9A9AAE);
  static const n6 = Color(0xFF6E6E85);
  static const n7 = Color(0xFF52526A); // secondary text
  static const n8 = Color(0xFF3B3B52);
  static const n9 = Color(0xFF14142B); // primary text

  /// Speaker colours S1–S4, plus "You". Distinct hues so speakers never look alike.
  static const speakers = [Color(0xFF4F46E5), Color(0xFF0F766E), Color(0xFFB45309), Color(0xFF7E22CE)];
  static const speakerYou = Color(0xFF0369A1);
}

class VRadius {
  VRadius._();
  static const chip = 8.0;
  static const card = 12.0;
  static const sheet = 20.0;
  static const pill = 999.0;
}

class VSpace {
  VSpace._();
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

class VText {
  VText._();
  // DS1 type scale. Height ≥ 1.5 on body so Devanagari matras never clip.
  static const display = TextStyle(fontSize: 32, height: 40 / 32, fontWeight: FontWeight.w600, color: VColors.n9);
  static const title = TextStyle(fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w600, color: VColors.n9);
  static const headline = TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600, color: VColors.n9);
  static const body = TextStyle(fontSize: 16, height: 1.5, fontWeight: FontWeight.w400, color: VColors.n9);
  static const label = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: VColors.n9);
  static const caption = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w400, color: VColors.n7);
}

ThemeData buildTheme({bool useGoogleFonts = true}) {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: VColors.primary,
      primary: VColors.primary,
      onPrimary: VColors.onPrimary,
      primaryContainer: VColors.primaryContainer,
      onPrimaryContainer: VColors.primary,
      secondary: VColors.accent,
      error: VColors.error,
      surface: VColors.n1,
      onSurface: VColors.n9,
      outline: VColors.n3,
    ),
    scaffoldBackgroundColor: VColors.n1,
  );

  final fallback = useGoogleFonts ? [GoogleFonts.notoSansDevanagari().fontFamily!] : null;
  TextTheme textTheme = base.textTheme;
  if (useGoogleFonts) textTheme = GoogleFonts.interTextTheme(textTheme);
  textTheme = textTheme.apply(bodyColor: VColors.n9, displayColor: VColors.n9, fontFamilyFallback: fallback);

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: const AppBarTheme(
      backgroundColor: VColors.n1,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: VColors.n9,
    ),
    cardTheme: CardThemeData(
      color: VColors.n0,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VRadius.card),
        side: const BorderSide(color: VColors.n3),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: VColors.primary,
        foregroundColor: VColors.onPrimary,
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: VColors.primary,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: VColors.n0,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(VRadius.chip),
        borderSide: const BorderSide(color: VColors.n3),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(VRadius.chip),
        borderSide: const BorderSide(color: VColors.n3),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(VRadius.chip),
        borderSide: const BorderSide(color: VColors.primary, width: 2),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: VColors.n0,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(VRadius.sheet))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: VColors.n0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VRadius.sheet)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: VColors.n9,
      actionTextColor: VColors.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VRadius.chip)),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: VColors.primary,
      unselectedLabelColor: VColors.n7,
      indicatorColor: VColors.primary,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: VColors.n3,
      labelStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      unselectedLabelStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
    ),
    dividerTheme: const DividerThemeData(color: VColors.n3, thickness: 1, space: 1),
  );
}
