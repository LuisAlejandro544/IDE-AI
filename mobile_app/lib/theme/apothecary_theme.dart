// Tema visual "Apothecary Forge" para AmberCode IDE.
// Diseñado específicamente sin colores azules, morados ni tonos apagados.
// Usa carbón bosque profundo (#121614), paneles estructurales (#181E1A),
// acentos vibrantes en ámbar (#F5A623), esmeralda (#2ECC71), coral (#FF6B5B)
// y miel dorada (#E5C158), con tipografía Plus Jakarta Sans y JetBrains Mono.

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

class ApothecaryColors {
  static const Color bgCanvas = Color(0xFF121614);
  static const Color bgPanel = Color(0xFF181E1A);
  static const Color bgElevated = Color(0xFF222A25);
  static const Color bgHover = Color(0xFF2B352F);
  static const Color borderHairline = Color(0xFF2F3B34);

  static const Color textPrimary = Color(0xFFF4F1EA);
  static const Color textSecondary = Color(0xFFB3C0B7);
  static const Color textMuted = Color(0xFF7D8E83);

  // Paleta vibrante sin azules ni morados
  static const Color amber = Color(0xFFF5A623);
  static const Color emerald = Color(0xFF2ECC71);
  static const Color coral = Color(0xFFFF6B5B);
  static const Color honey = Color(0xFFE5C158);
  static const Color mintClass = Color(0xFF52BE80);
  static const Color mossComment = Color(0xFF6E8774);
}

class ApothecaryTheme {
  static ThemeData buildTheme() {
    final baseText = GoogleFonts.plusJakartaSansTextTheme().apply(
      bodyColor: ApothecaryColors.textPrimary,
      displayColor: ApothecaryColors.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ApothecaryColors.bgCanvas,
      colorScheme: const ColorScheme.dark(
        primary: ApothecaryColors.amber,
        onPrimary: ApothecaryColors.bgCanvas,
        secondary: ApothecaryColors.emerald,
        onSecondary: ApothecaryColors.bgCanvas,
        tertiary: ApothecaryColors.coral,
        surface: ApothecaryColors.bgPanel,
        onSurface: ApothecaryColors.textPrimary,
        error: ApothecaryColors.coral,
        onError: ApothecaryColors.bgCanvas,
        outline: ApothecaryColors.borderHairline,
      ),
      textTheme: baseText,
      appBarTheme: AppBarTheme(
        backgroundColor: ApothecaryColors.bgPanel,
        foregroundColor: ApothecaryColors.textPrimary,
        elevation: 0,
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: ApothecaryColors.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: ApothecaryColors.bgPanel,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: ApothecaryColors.borderHairline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ApothecaryColors.bgCanvas,
        hintStyle: const TextStyle(color: ApothecaryColors.textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ApothecaryColors.borderHairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ApothecaryColors.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ApothecaryColors.amber, width: 1.6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ApothecaryColors.amber,
          foregroundColor: ApothecaryColors.bgCanvas,
          minimumSize: const Size(48, 48),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: ApothecaryColors.borderHairline,
        thickness: 1,
      ),
    );
  }

  static TextStyle monoStyle({double fontSize = 14, Color? color}) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      height: 1.55,
      color: color ?? ApothecaryColors.textPrimary,
    );
  }
}
