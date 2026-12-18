import 'package:material_ui/material_ui.dart';

/// Colours from the QaliFleet prototype (QSL_Fleet_Prototype_v44.html).
abstract final class Brand {
  static const black = Color(0xFF14130F);
  static const ink = Color(0xFF241F1B);
  static const mustard = Color(0xFFEAAB3A);
  static const amber = Color(0xFFE08E0B);
  static const sand = Color(0xFFEFECE5);
  static const line = Color(0xFFE3DCC9);
  static const muted = Color(0xFF6E6559);
  static const ok = Color(0xFF457B4A);
  static const bad = Color(0xFFA34337);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.mustard,
    primary: Brand.black,
    onPrimary: Colors.white,
    secondary: Brand.mustard,
    onSecondary: Brand.black,
    error: Brand.bad,
    surface: Colors.white,
    onSurface: Brand.ink,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: Brand.sand,
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.black,
      foregroundColor: Colors.white,
      centerTitle: false,
    ),
    dividerColor: Brand.line,
    cardTheme: const CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Brand.line),
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        foregroundColor: Brand.black,
        side: const BorderSide(color: Brand.black),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: Brand.line),
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
    ),
  );
}
