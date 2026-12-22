import 'package:flutter/material.dart';

class C {
  static const Color bg = Color(0xFF0D1B1E);
  static const Color surface = Color(0xFF14292D);
  static const Color surface2 = Color(0xFF1B363B);
  static const Color line = Color(0xFF27474D);
  static const Color text = Color(0xFFF2F5F0);
  static const Color muted = Color(0xFF9FB6B3);
  static const Color orange = Color(0xFFFF7A2F);
  static const Color lime = Color(0xFFC8F169);
  static const Color rangeBand = Color(0xFF2E5A52);
}

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      primary: C.orange,
      secondary: C.lime,
      surface: C.surface,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.bg,
      foregroundColor: C.text,
      elevation: 0,
      centerTitle: false,
    ),
    chipTheme: const ChipThemeData(side: BorderSide(color: C.line)),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.surface2,
      contentTextStyle: TextStyle(color: C.text),
    ),
  );
}
